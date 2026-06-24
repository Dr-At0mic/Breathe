#!/usr/bin/env python
"""
Quick smoke-test: single forward pass through teacher and student.

Usage:
  python scripts/smoke_test.py
"""

import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import torch
from src.utils.config import load_config
from src.data.graph_builder  import build_graph
from src.models.gcn_transgru import GCNTRANSGRUTeacher, GCNTRANSGRUStudent, build_normalised_adj

def main():
    cfg = load_config("config.yaml")
    cfg["teacher_model"]["gcn_in_channels"] = 8

    city_dicts = cfg["data"]["cities"]
    C = len(city_dicts)
    W = cfg["data"]["window_size"]
    F = cfg["teacher_model"]["gcn_in_channels"]
    B = 4   # batch size

    edge_index, edge_weight = build_graph(city_dicts)
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=C)

    dummy = torch.randn(B, C, W, F)

    teacher = GCNTRANSGRUTeacher(cfg).eval()
    student = GCNTRANSGRUStudent(cfg).eval()

    with torch.no_grad():
        t_out, t_hid = teacher(dummy, adj)
        s_out, s_hid = student(dummy, adj)

    print(f"\n✓ Teacher forward  →  logits={tuple(t_out.shape)}  hidden={tuple(t_hid.shape)}")
    print(f"✓ Student forward  →  logits={tuple(s_out.shape)}  hidden={tuple(s_hid.shape)}")
    print(f"\n  Teacher params: {teacher.count_parameters():,}")
    print(f"  Student params: {student.count_parameters():,}")
    print("\nSmoke test PASSED ✓")

if __name__ == "__main__":
    main()
