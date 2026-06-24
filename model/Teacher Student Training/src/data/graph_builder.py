"""
Graph construction for spatial city dependencies.

Nodes  = Indian cities.
Edges  = connect cities within a haversine distance threshold; 
         k-NN fallback ensures the graph remains connected.

Returns a torch_geometric-compatible edge_index and edge_weight tensor.
"""

import logging
import math
from typing import List, Tuple, Dict

import numpy as np
import torch

logger = logging.getLogger(__name__)


# ─────────────────────────────────────────────────────────────────────────────
# Haversine distance
# ─────────────────────────────────────────────────────────────────────────────

def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Return great-circle distance in kilometres."""
    R = 6371.0  # Earth radius km
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi  = math.radians(lat2 - lat1)
    dlam  = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlam / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def build_distance_matrix(cities: List[dict]) -> np.ndarray:
    """Return symmetric (N, N) distance matrix in km."""
    N = len(cities)
    D = np.zeros((N, N))
    for i in range(N):
        for j in range(N):
            if i != j:
                D[i, j] = haversine_km(
                    cities[i]["lat"], cities[i]["lon"],
                    cities[j]["lat"], cities[j]["lon"],
                )
    return D


# ─────────────────────────────────────────────────────────────────────────────
# Edge construction
# ─────────────────────────────────────────────────────────────────────────────

def build_graph(
    cities: List[dict],
    distance_threshold_km: float = 1500.0,
    top_k_neighbors: int = 3,
    self_loops: bool = True,
) -> Tuple[torch.Tensor, torch.Tensor]:
    """
    Build spatial graph from city coordinates.

    Strategy
    --------
    1. Connect cities within distance_threshold_km.
    2. For isolated nodes, connect to their top_k_neighbors.
    3. Optionally add self-loops.
    4. Edge weight = Gaussian kernel of distance (closer → weight ≈ 1).

    Returns
    -------
    edge_index : (2, E) LongTensor  — COO format
    edge_weight: (E,)  FloatTensor  — Gaussian-kernel weights
    """
    N = len(cities)
    D = build_distance_matrix(cities)

    # Gaussian kernel bandwidth = mean distance
    sigma = D[D > 0].mean()

    edges: List[Tuple[int, int]] = []
    weights: List[float] = []

    # Threshold-based edges
    for i in range(N):
        for j in range(N):
            if i == j:
                continue
            if D[i, j] <= distance_threshold_km:
                edges.append((i, j))
                weights.append(math.exp(-(D[i, j] ** 2) / (2 * sigma ** 2)))

    # k-NN fallback for any isolated node
    for i in range(N):
        neighbours = [e[1] for e in edges if e[0] == i]
        if len(neighbours) < top_k_neighbors:
            sorted_j = np.argsort(D[i])
            for j in sorted_j:
                if j == i:
                    continue
                if j not in neighbours:
                    edges.append((i, int(j)))
                    weights.append(math.exp(-(D[i, j] ** 2) / (2 * sigma ** 2)))
                    neighbours.append(int(j))
                if len(neighbours) >= top_k_neighbors:
                    break

    # Self-loops
    if self_loops:
        for i in range(N):
            edges.append((i, i))
            weights.append(1.0)

    if not edges:
        raise RuntimeError("Graph has no edges — check distance_threshold_km")

    edge_index  = torch.tensor(edges, dtype=torch.long).t().contiguous()   # (2, E)
    edge_weight = torch.tensor(weights, dtype=torch.float32)                # (E,)

    logger.info(
        f"Graph built: {N} nodes | {edge_index.shape[1]} edges "
        f"(threshold={distance_threshold_km} km, self_loops={self_loops})"
    )
    return edge_index, edge_weight


def city_graph_summary(cities: List[dict], edge_index: torch.Tensor) -> str:
    """Human-readable graph summary."""
    N = len(cities)
    E = edge_index.shape[1]
    lines = [
        "=" * 55,
        f"  City Graph  ({N} nodes, {E} edges)",
        "-" * 55,
    ]
    for i, city in enumerate(cities):
        deg = (edge_index[0] == i).sum().item()
        lines.append(f"  [{i:2d}] {city['name']:<15} degree={deg}")
    lines.append("=" * 55)
    return "\n".join(lines)
