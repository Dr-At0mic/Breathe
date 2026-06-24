"""
GCN-TRANSGRU Teacher & Student Models

Architecture
─────────────────────────────────────────────────────────────────
 INPUT  (B, C, W, F)   B=batch, C=cities, W=window, F=features
   │
   ▼
 PER-TIMESTEP GCN ENCODER
   └─ Applies GCN at every timestep to capture time-varying spatial
      correlations.  Output: (B, C, W, gcn_out_channels)
   │
   ▼
 TEMPORAL BLOCK per city
   ├─ Transformer Encoder  (multi-head attention)
   │   Input:  (B*C, W, F + gcn_out)
   │   Output: (B*C, W, d_model)
   │
   └─ Bidirectional GRU
       Output: concat(fwd, bwd) → (B*C, 2 * gru_hidden_size)
   │
   ▼
 FORECAST HEAD
   └─ Linear → GELU → Dropout → Linear → (B, C, output_dim)
─────────────────────────────────────────────────────────────────
"""

import math
import logging
from typing import Optional, Tuple

import torch
import torch.nn as nn
import torch.nn.functional as F
from torch import Tensor

logger = logging.getLogger(__name__)


# ─────────────────────────────────────────────────────────────────────────────
# GCN convolution (no torch_geometric dependency)
# ─────────────────────────────────────────────────────────────────────────────

class GCNConvLayer(nn.Module):
    """Single GCN convolution: H' = σ( D̂^{-1/2} Â D̂^{-1/2} H W )"""

    def __init__(self, in_channels: int, out_channels: int, bias: bool = True):
        super().__init__()
        self.weight = nn.Parameter(torch.empty(in_channels, out_channels))
        if bias:
            self.bias = nn.Parameter(torch.zeros(out_channels))
        else:
            self.bias = None
        self._reset_parameters()

    def _reset_parameters(self):
        nn.init.kaiming_uniform_(self.weight, a=math.sqrt(5))


class GCNEncoder(nn.Module):
    """
    Stacked GCN encoder operating on the city graph.

    Input:   (B, C, F_in)   — batch of node feature matrices
    Output:  (B, C, F_out)
    """

    def __init__(
        self,
        in_channels: int,
        hidden_channels: int,
        out_channels: int,
        num_layers: int = 2,
        dropout: float = 0.2,
    ):
        super().__init__()
        dims = [in_channels] + [hidden_channels] * (num_layers - 1) + [out_channels]
        self.convs = nn.ModuleList(
            [GCNConvLayer(dims[i], dims[i + 1]) for i in range(num_layers)]
        )
        self.bns = nn.ModuleList(
            [nn.BatchNorm1d(dims[i + 1]) for i in range(num_layers)]
        )
        self.dropout = nn.Dropout(dropout)
        self.act = nn.GELU()

    def forward(self, x: Tensor, adj: Tensor) -> Tensor:
        """
        x   : (B, C, F_in)
        adj : (C, C) normalised adjacency — same for all samples in batch
        """
        B, C, _ = x.shape

        for i, (conv, bn) in enumerate(zip(self.convs, self.bns)):
            adj_expanded = adj.unsqueeze(0).expand(B, -1, -1)

            support = x @ conv.weight
            out     = torch.bmm(adj_expanded, support)

            if conv.bias is not None:
                out = out + conv.bias

            out = bn(out.view(B * C, -1)).view(B, C, -1)
            out = self.act(out)

            if i < len(self.convs) - 1:
                out = self.dropout(out)

            x = out

        return x


# ─────────────────────────────────────────────────────────────────────────────
# Positional Encoding for Transformer
# ─────────────────────────────────────────────────────────────────────────────

class PositionalEncoding(nn.Module):
    """Standard sinusoidal positional encoding."""

    def __init__(self, d_model: int, max_len: int = 512, dropout: float = 0.1):
        super().__init__()
        self.dropout = nn.Dropout(dropout)

        pe = torch.zeros(max_len, d_model)
        pos = torch.arange(0, max_len).unsqueeze(1).float()
        div = torch.exp(
            torch.arange(0, d_model, 2).float() * (-math.log(10000.0) / d_model)
        )
        pe[:, 0::2] = torch.sin(pos * div)
        pe[:, 1::2] = torch.cos(pos * div)
        self.register_buffer("pe", pe)

    def _load_from_state_dict(self, state_dict, prefix, local_metadata, strict, missing_keys, unexpected_keys, error_msgs):
        pe_key = prefix + "pe"
        if pe_key in state_dict:
            pe_val = state_dict[pe_key]
            if pe_val.dim() == 3 and pe_val.size(0) == 1:
                state_dict[pe_key] = pe_val.squeeze(0)
        super()._load_from_state_dict(state_dict, prefix, local_metadata, strict, missing_keys, unexpected_keys, error_msgs)

    def forward(self, x: Tensor) -> Tensor:
        """x: (B, T, d_model)"""
        x = x + self.pe[: x.size(1), :]
        return self.dropout(x)


# ─────────────────────────────────────────────────────────────────────────────
# TRANSGRU Block (Transformer → Bidirectional GRU)
# ─────────────────────────────────────────────────────────────────────────────

class TRANSGRUBlock(nn.Module):
    """
    Transformer-Encoder → Bidirectional GRU temporal block.

    Input:  (B*C, W, d_in)
    Output: (B*C, output_size)  where output_size = 2 * gru_hidden_size
    """

    def __init__(
        self,
        d_in: int,
        d_model: int,
        nhead: int,
        num_transformer_layers: int,
        dim_feedforward: int,
        gru_hidden_size: int,
        gru_num_layers: int,
        dropout: float = 0.1,
    ):
        super().__init__()

        self.input_proj = nn.Linear(d_in, d_model) if d_in != d_model else nn.Identity()
        self.pos_enc = PositionalEncoding(d_model, dropout=dropout)

        encoder_layer = nn.TransformerEncoderLayer(
            d_model=d_model,
            nhead=nhead,
            dim_feedforward=dim_feedforward,
            dropout=dropout,
            activation="gelu",
            batch_first=True,
            norm_first=True,
        )
        self.transformer = nn.TransformerEncoder(
            encoder_layer,
            num_layers=num_transformer_layers,
            enable_nested_tensor=False,
        )

        self.gru = nn.GRU(
            input_size=d_model,
            hidden_size=gru_hidden_size,
            num_layers=gru_num_layers,
            batch_first=True,
            bidirectional=True,
            dropout=dropout if gru_num_layers > 1 else 0.0,
        )

        self.output_size = gru_hidden_size * 2

    def forward(self, x: Tensor) -> Tensor:
        """
        x: (B*C, W, d_in)
        Returns: (B*C, 2 * gru_hidden_size)
        """
        x = self.input_proj(x)
        x = self.pos_enc(x)
        x = self.transformer(x)
        _, h_n = self.gru(x)   # h_n: (num_layers*2, B*C, hidden)
        h_fwd = h_n[-2]        # last layer forward
        h_bwd = h_n[-1]        # last layer backward
        return torch.cat([h_fwd, h_bwd], dim=-1)


# ─────────────────────────────────────────────────────────────────────────────
# Normalised adjacency helper
# ─────────────────────────────────────────────────────────────────────────────

def build_normalised_adj(edge_index: Tensor, edge_weight: Tensor, num_nodes: int) -> Tensor:
    """
    Build D̂^{-1/2} Â D̂^{-1/2} from edge_index / edge_weight.
    Returns a dense (N, N) float tensor.
    """
    A = torch.zeros(num_nodes, num_nodes)
    A[edge_index[0], edge_index[1]] = edge_weight

    D_inv_sqrt = torch.diag(A.sum(dim=1).clamp(min=1e-6).pow(-0.5))
    adj_norm = D_inv_sqrt @ A @ D_inv_sqrt
    return adj_norm


# ─────────────────────────────────────────────────────────────────────────────
# Teacher: GCN-TRANSGRU with per-timestep GCN & BiGRU
# ─────────────────────────────────────────────────────────────────────────────

class GCNTRANSGRUTeacher(nn.Module):
    """
    Full teacher model with per-timestep spatial processing and
    bidirectional GRU.

    Forward signature
    -----------------
    x   : (B, C, W, F)
    adj : (C, C)

    Returns
    -------
    logits     : (B, C, output_dim)
    hidden_rep : (B, C, 2 * gru_hidden)
    """

    def __init__(self, cfg: dict):
        super().__init__()
        tm = cfg["teacher_model"]
        gcn_in  = tm["gcn_in_channels"]
        gcn_hid = tm["gcn_hidden_channels"]
        gcn_out = tm["gcn_out_channels"]

        self.gcn = GCNEncoder(
            in_channels=gcn_in,
            hidden_channels=gcn_hid,
            out_channels=gcn_out,
            num_layers=tm["gcn_num_layers"],
            dropout=tm["gcn_dropout"],
        )

        self.transgru = TRANSGRUBlock(
            d_in=gcn_out + gcn_in,
            d_model=tm["transformer_d_model"],
            nhead=tm["transformer_nhead"],
            num_transformer_layers=tm["transformer_num_layers"],
            dim_feedforward=tm["transformer_dim_feedforward"],
            gru_hidden_size=tm["gru_hidden_size"],
            gru_num_layers=tm["gru_num_layers"],
            dropout=tm.get("transformer_dropout", 0.1),
        )

        hidden_out = self.transgru.output_size
        self.head = nn.Sequential(
            nn.Linear(hidden_out, hidden_out // 2),
            nn.GELU(),
            nn.Dropout(0.1),
            nn.Linear(hidden_out // 2, tm["output_dim"]),
        )

        self._init_weights()

    def _init_weights(self):
        for m in self.modules():
            if isinstance(m, nn.Linear):
                nn.init.xavier_uniform_(m.weight)
                if m.bias is not None:
                    nn.init.zeros_(m.bias)

    def forward(
        self, x: Tensor, adj: Tensor
    ) -> Tuple[Tensor, Tensor]:
        B, C, W, F_in = x.shape

        # ── Per-timestep GCN: spatial at every time step ────────────────
        x_perm = x.permute(0, 2, 1, 3).reshape(B * W, C, F_in)  # (B*W, C, F)
        gcn_out = self.gcn(x_perm, adj)                           # (B*W, C, gcn_out)
        gcn_out = gcn_out.view(B, W, C, -1).permute(0, 2, 1, 3)  # (B, C, W, gcn_out)

        # ── Concatenate original features + spatial context ─────────────
        x_cat = torch.cat([x, gcn_out], dim=-1)    # (B, C, W, F_in + gcn_out)
        x_flat = x_cat.view(B * C, W, -1)          # (B*C, W, F_in + gcn_out)

        hidden = self.transgru(x_flat)              # (B*C, 2*gru_hidden)
        hidden_bc = hidden.view(B, C, -1)           # (B, C, 2*gru_hidden)

        logits = self.head(hidden_bc)               # (B, C, output_dim)

        return logits, hidden_bc

    def count_parameters(self) -> int:
        return sum(p.numel() for p in self.parameters() if p.requires_grad)


# ─────────────────────────────────────────────────────────────────────────────
# Student: compact GCN-TRANSGRU with proper head
# ─────────────────────────────────────────────────────────────────────────────

class GCNTRANSGRUStudent(nn.Module):
    """
    Distilled student model.  Shares the same forward API as the teacher.
    Uses per-timestep GCN and bidirectional GRU like the teacher.
    """

    def __init__(self, cfg: dict):
        super().__init__()
        sm = cfg["student_model"]
        gcn_in  = cfg["teacher_model"]["gcn_in_channels"]
        gcn_hid = sm["gcn_hidden_channels"]
        gcn_out = sm["gcn_out_channels"]

        self.gcn = GCNEncoder(
            in_channels=gcn_in,
            hidden_channels=gcn_hid,
            out_channels=gcn_out,
            num_layers=sm["gcn_num_layers"],
            dropout=0.1,
        )

        self.transgru = TRANSGRUBlock(
            d_in=gcn_out + gcn_in,
            d_model=sm["transformer_d_model"],
            nhead=sm["transformer_nhead"],
            num_transformer_layers=sm["transformer_num_layers"],
            dim_feedforward=sm["transformer_dim_feedforward"],
            gru_hidden_size=sm["gru_hidden_size"],
            gru_num_layers=sm["gru_num_layers"],
            dropout=sm.get("transformer_dropout", 0.1),
        )

        student_out = self.transgru.output_size
        self.head = nn.Sequential(
            nn.Linear(student_out, student_out // 2),
            nn.GELU(),
            nn.Dropout(0.1),
            nn.Linear(student_out // 2, sm["output_dim"]),
        )

        # Projection to match teacher hidden dim for KD loss
        teacher_hidden = cfg["teacher_model"]["gru_hidden_size"] * 2  # BiGRU
        self.kd_proj = nn.Linear(student_out, teacher_hidden)

        self._init_weights()

    def _init_weights(self):
        for m in self.modules():
            if isinstance(m, nn.Linear):
                nn.init.xavier_uniform_(m.weight)
                if m.bias is not None:
                    nn.init.zeros_(m.bias)

    def forward(
        self, x: Tensor, adj: Tensor
    ) -> Tuple[Tensor, Tensor]:
        B, C, W, F_in = x.shape

        # ── Per-timestep GCN ────────────────────────────────────────────
        x_perm = x.permute(0, 2, 1, 3).reshape(B * W, C, F_in)
        gcn_out = self.gcn(x_perm, adj)
        gcn_out = gcn_out.view(B, W, C, -1).permute(0, 2, 1, 3)

        x_cat = torch.cat([x, gcn_out], dim=-1)
        x_flat = x_cat.view(B * C, W, -1)

        hidden    = self.transgru(x_flat)
        hidden_bc = hidden.view(B, C, -1)

        logits    = self.head(hidden_bc)
        kd_hidden = self.kd_proj(hidden_bc)

        return logits, kd_hidden

    def count_parameters(self) -> int:
        return sum(p.numel() for p in self.parameters() if p.requires_grad)
