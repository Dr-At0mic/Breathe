#!/usr/bin/env python
"""
Verify model parameter counts.

Expected:
  Teacher : ~284,917
  Student : ~43,347

Usage:
  python scripts/verify_params.py
"""

import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from src.utils.config import load_config
from src.models.gcn_transgru import GCNTRANSGRUTeacher, GCNTRANSGRUStudent

def count_layer_params(model):
    rows = []
    for name, param in model.named_parameters():
        if param.requires_grad:
            rows.append((name, param.numel()))
    return rows

def main():
    cfg = load_config("config.yaml")
    cfg["teacher_model"]["gcn_in_channels"] = 8   # 8 feature columns

    teacher = GCNTRANSGRUTeacher(cfg)
    student = GCNTRANSGRUStudent(cfg)

    n_t = teacher.count_parameters()
    n_s = student.count_parameters()

    print("\n" + "=" * 65)
    print(f"  {'Model':<12} {'Parameters':>12}  {'Target':>12}  {'Δ':>8}")
    print("  " + "-" * 61)
    print(f"  {'Teacher':<12} {n_t:>12,}  {'~284,917':>12}  {n_t - 284917:>+8,}")
    print(f"  {'Student':<12} {n_s:>12,}  {'~43,347':>12}  {n_s - 43347:>+8,}")
    print("=" * 65)

    print("\nTeacher layer breakdown:")
    for name, n in count_layer_params(teacher):
        print(f"  {name:<55} {n:>8,}")

    print("\nStudent layer breakdown:")
    for name, n in count_layer_params(student):
        print(f"  {name:<55} {n:>8,}")

if __name__ == "__main__":
    main()
