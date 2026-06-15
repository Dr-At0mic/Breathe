#!/usr/bin/env python
"""
Generate model documentation assets: architecture diagram, spatial graph,
live forecast charts, and real-time accuracy report (Open-Meteo).

Usage (from repo root):
  npm run ml:doc-assets

Or:
  cd services/ml-serving
  .venv/Scripts/python scripts/generate_doc_assets.py
"""

from __future__ import annotations

import asyncio
import json
import math
import os
import sys
from datetime import datetime, timezone

import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch
import numpy as np

_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, _ROOT)

from app.graph import build_graph_json  # noqa: E402
from app.inference import Predictor  # noqa: E402
from app.openmeteo import build_window  # noqa: E402
import httpx  # noqa: E402

# Import live eval
_SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _SCRIPTS)
from live_accuracy_2h import run_eval  # noqa: E402

REPO_ROOT = os.path.abspath(os.path.join(_ROOT, "..", ".."))
ASSETS_DIR = os.path.join(REPO_ROOT, "docs", "assets", "model")
ARTIFACTS = os.environ.get("ARTIFACTS_DIR", os.path.join(_ROOT, "artifacts"))

# Reference offline metrics (student, 29 cities — from training eval)
OFFLINE_METRICS = {
    "held_out_test": {
        "PM2.5": 0.954,
        "PM10": 0.911,
        "NO2": 0.972,
        "overall": 0.945,
    },
    "out_of_time_2025": {
        "PM2.5": 0.912,
        "PM10": 0.910,
        "NO2": 0.959,
        "overall": 0.927,
    },
}

BRAND = {
    "primary": "#1c6d25",
    "secondary": "#00649b",
    "accent": "#9df197",
    "muted": "#747c7e",
    "bg": "#f0f4f6",
    "danger": "#a83836",
}


def _ensure_dir() -> str:
    os.makedirs(ASSETS_DIR, exist_ok=True)
    return ASSETS_DIR


def _save(fig: plt.Figure, name: str) -> str:
    path = os.path.join(ASSETS_DIR, name)
    fig.savefig(path, dpi=150, bbox_inches="tight", facecolor="white")
    plt.close(fig)
    return path


def plot_architecture() -> str:
    """GCN-TransGRU block diagram (student deployed model)."""
    fig, ax = plt.subplots(figsize=(11, 7))
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 10)
    ax.axis("off")
    ax.set_title("GCN-TransGRU Student — Inference Architecture", fontsize=14, fontweight="bold", pad=12)

    def box(x, y, w, h, text, color, fontsize=9):
        rect = FancyBboxPatch(
            (x, y), w, h, boxstyle="round,pad=0.03,rounding_size=0.15",
            facecolor=color, edgecolor="#2c3436", linewidth=1.2, alpha=0.92,
        )
        ax.add_patch(rect)
        ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=fontsize, wrap=True)

    def arrow(x1, y1, x2, y2):
        ax.add_patch(FancyArrowPatch(
            (x1, y1), (x2, y2), arrowstyle="-|>", mutation_scale=14,
            color="#2c3436", linewidth=1.5, shrinkA=4, shrinkB=4,
        ))

    box(0.5, 8.2, 9, 0.9, "INPUT  (1, 29 cities, 48 hours, 14 features)  —  MinMax normalized per city",
        BRAND["bg"], 10)

    box(1.2, 6.5, 7.6, 1.1, "PER-TIMESTEP GCN  (2 layers, 32→32)\nSpatial mixing on haversine + k-NN graph (≤1500 km, k=3)",
        "#d4ecd6")
    arrow(5, 8.2, 5, 7.6)

    box(1.2, 4.8, 7.6, 1.1, "TRANSFORMER ENCODER  (d=64, 4 heads, 2 layers)\nPer-city temporal self-attention",
        "#c5e3f5")
    arrow(5, 6.5, 5, 5.9)

    box(1.2, 3.1, 7.6, 1.1, "BIDIRECTIONAL GRU  (hidden=96, 2 layers)\nTemporal state per city",
        "#e8dff5")
    arrow(5, 4.8, 5, 4.2)

    box(1.2, 1.4, 7.6, 1.1, "FORECAST HEAD  →  OUTPUT  (1, 29, 3)\nPM2.5 · PM10 · NO2  (denormalize with scalers.json)",
        BRAND["accent"])
    arrow(5, 3.1, 5, 2.5)

    box(0.5, 0.1, 4.2, 0.9, "Teacher (~4.86M params)\nKD distilled → Student (~490k)",
        "#fff3cd", 8)
    box(5.3, 0.1, 4.2, 0.9, "ONNX Runtime  ·  adjacency baked in\nstudent-29city-v1",
        "#fff", 8)

    return _save(fig, "architecture.png")


def _project_india(lat: float, lon: float) -> tuple[float, float]:
    x = (lon - 68) / (97 - 68) * 10
    y = (35 - lat) / (35 - 8) * 10
    return x, y


def plot_spatial_graph(predictor: Predictor) -> str:
    meta = predictor.meta
    gparams = meta.get("graph", {})
    graph = build_graph_json(
        predictor.city_coords,
        distance_threshold_km=gparams.get("distance_threshold_km", 1500),
        top_k_neighbors=gparams.get("top_k_neighbors", 3),
    )
    nodes = graph["nodes"]
    links = graph["links"]

    fig, ax = plt.subplots(figsize=(12, 8))
    ax.set_facecolor(BRAND["bg"])
    ax.set_xlim(-0.5, 10.5)
    ax.set_ylim(-0.5, 10.5)
    ax.set_aspect("equal")
    ax.axis("off")
    ax.set_title("29-City Spatial Graph (GCN edges)", fontsize=14, fontweight="bold")

    pos = {n["id"]: _project_india(n["lat"], n["lon"]) for n in nodes}
    for link in links:
        s, t = link["source"], link["target"]
        if s not in pos or t not in pos:
            continue
        x1, y1 = pos[s]
        x2, y2 = pos[t]
        w = min(0.9, 0.15 + link["weight"] * 0.5)
        ax.plot([x1, x2], [y1, y2], color=BRAND["primary"], alpha=0.25 + link["weight"] * 0.35,
                linewidth=w, zorder=1)

    for n in nodes:
        x, y = pos[n["id"]]
        ax.scatter(x, y, s=55, c=BRAND["primary"], edgecolors="white", linewidths=0.8, zorder=3)
        ax.text(x + 0.12, y + 0.05, n["name"], fontsize=6.5, color="#2c3436", zorder=4)

    ax.text(0.02, 0.02,
            f"Edge rule: distance ≤ {gparams.get('distance_threshold_km', 1500)} km + k-NN={gparams.get('top_k_neighbors', 3)}\n"
            f"Weight: Gaussian kernel on haversine distance · σ≈{graph['params']['sigma_km']} km",
            transform=ax.transAxes, fontsize=8, color=BRAND["muted"], va="bottom")
    return _save(fig, "spatial_graph.png")


def plot_offline_r2() -> str:
    pollutants = ["PM2.5", "PM10", "NO2", "Overall"]
    held = [OFFLINE_METRICS["held_out_test"][p.replace(".", "").replace("Overall", "overall").replace("PM25", "PM2.5")] if p != "Overall"
            else OFFLINE_METRICS["held_out_test"]["overall"] for p in pollutants]
    # fix keys
    held = [
        OFFLINE_METRICS["held_out_test"]["PM2.5"],
        OFFLINE_METRICS["held_out_test"]["PM10"],
        OFFLINE_METRICS["held_out_test"]["NO2"],
        OFFLINE_METRICS["held_out_test"]["overall"],
    ]
    oot = [
        OFFLINE_METRICS["out_of_time_2025"]["PM2.5"],
        OFFLINE_METRICS["out_of_time_2025"]["PM10"],
        OFFLINE_METRICS["out_of_time_2025"]["NO2"],
        OFFLINE_METRICS["out_of_time_2025"]["overall"],
    ]

    x = np.arange(len(pollutants))
    w = 0.35
    fig, ax = plt.subplots(figsize=(9, 5))
    b1 = ax.bar(x - w / 2, held, w, label="Held-out test (≤2024 train)", color=BRAND["primary"])
    b2 = ax.bar(x + w / 2, oot, w, label="Out-of-time 2025 (never seen in training)", color=BRAND["secondary"])
    ax.set_ylabel("R²")
    ax.set_ylim(0.85, 1.0)
    ax.set_xticks(x)
    ax.set_xticklabels(pollutants)
    ax.set_title("Offline Evaluation — Student Model (29 cities)", fontweight="bold")
    ax.legend()
    ax.grid(axis="y", alpha=0.3)
    for bars in (b1, b2):
        for bar in bars:
            ax.text(bar.get_x() + bar.get_width() / 2, bar.get_height() + 0.003,
                    f"{bar.get_height():.3f}", ha="center", va="bottom", fontsize=8)
    return _save(fig, "offline_r2.png")


def plot_live_accuracy(eval_data: dict) -> str:
    pollutants = ["PM2.5", "PM10", "NO2"]
    mae = [eval_data["vs_current"][p]["mae"] for p in pollutants]
    r2 = [eval_data["vs_current"][p]["r2"] for p in pollutants]

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11, 4.5))
    colors = [BRAND["primary"], BRAND["secondary"], "#4b626e"]

    ax1.bar(pollutants, mae, color=colors)
    ax1.set_title("Live MAE vs current Open-Meteo (µg/m³)", fontweight="bold")
    ax1.set_ylabel("MAE")
    ax1.grid(axis="y", alpha=0.3)
    for i, v in enumerate(mae):
        ax1.text(i, v + 0.3, f"{v:.2f}", ha="center", fontsize=9)

    ax2.bar(pollutants, r2, color=colors)
    ax2.set_title("Live R² vs current Open-Meteo (29 cities)", fontweight="bold")
    ax2.set_ylim(0.8, 1.0)
    ax2.set_ylabel("R²")
    ax2.grid(axis="y", alpha=0.3)
    for i, v in enumerate(r2):
        ax2.text(i, v + 0.005, f"{v:.3f}", ha="center", fontsize=9)

    ts = eval_data.get("evaluated_at", "")[:19]
    fig.suptitle(f"Real-Time 2h-Lag Evaluation — {ts} UTC", fontsize=12, y=1.02)
    fig.tight_layout()
    return _save(fig, "live_accuracy.png")


def plot_prediction_scatter(eval_data: dict) -> str:
    cities = eval_data["cities"]
    pred = np.array([c["predicted_pm25"] for c in cities])
    actual = np.array([c["actual_now_pm25"] if c["actual_now_pm25"] is not None else np.nan for c in cities])
    names = [c["city"] for c in cities]
    mask = np.isfinite(pred) & np.isfinite(actual)

    fig, ax = plt.subplots(figsize=(8, 8))
    ax.scatter(actual[mask], pred[mask], c=BRAND["primary"], s=70, alpha=0.75, edgecolors="white")
    lo = min(actual[mask].min(), pred[mask].min()) * 0.9
    hi = max(actual[mask].max(), pred[mask].max()) * 1.05
    ax.plot([lo, hi], [lo, hi], "r--", lw=1.5, label="Perfect prediction")
    ax.set_xlabel("Actual PM2.5 (Open-Meteo, current hour) µg/m³")
    ax.set_ylabel("Predicted PM2.5 (model) µg/m³")
    ax.set_title("PM2.5 — Predicted vs Actual (all 29 cities)", fontweight="bold")
    ax.grid(alpha=0.3)
    ax.legend()

    # Label outliers / high pollution
    for i in np.where(mask)[0]:
        if actual[i] > 80 or abs(pred[i] - actual[i]) > 25:
            ax.annotate(names[i], (actual[i], pred[i]), fontsize=7, alpha=0.85,
                        xytext=(4, 4), textcoords="offset points")

    m = eval_data["vs_current"]["PM2.5"]
    ax.text(0.03, 0.97, f"R²={m['r2']:.3f}  MAE={m['mae']:.2f}  n={m['n']}",
            transform=ax.transAxes, va="top", fontsize=9,
            bbox=dict(boxstyle="round", facecolor="white", alpha=0.8))
    return _save(fig, "prediction_scatter_pm25.png")


def plot_forecast_bars(eval_data: dict) -> str:
    cities = sorted(eval_data["cities"], key=lambda c: c["predicted_pm25"], reverse=True)[:12]
    names = [c["city"][:10] for c in cities]
    pred = [c["predicted_pm25"] for c in cities]
    actual = [c["actual_now_pm25"] or 0 for c in cities]

    fig, ax = plt.subplots(figsize=(11, 5))
    x = np.arange(len(names))
    w = 0.38
    ax.bar(x - w / 2, pred, w, label="Model prediction", color=BRAND["primary"])
    ax.bar(x + w / 2, actual, w, label="Open-Meteo (current)", color=BRAND["secondary"], alpha=0.85)
    ax.set_xticks(x)
    ax.set_xticklabels(names, rotation=35, ha="right")
    ax.set_ylabel("PM2.5 µg/m³")
    ax.set_title("Top 12 Cities by Predicted PM2.5 — Live Snapshot", fontweight="bold")
    ax.legend()
    ax.grid(axis="y", alpha=0.3)
    return _save(fig, "forecast_top_cities.png")


def plot_data_flow() -> str:
    fig, ax = plt.subplots(figsize=(12, 4))
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 4)
    ax.axis("off")
    ax.set_title("Live Inference Data Flow", fontsize=13, fontweight="bold")

    stages = [
        (0.3, "Open-Meteo\n(air + weather)", "#c5e3f5"),
        (2.5, "48h window\n+ MinMax norm", "#d4ecd6"),
        (4.7, "ONNX Student\nGCN-TransGRU", BRAND["accent"]),
        (6.9, "Denormalize\nPM2.5/PM10/NO2", "#fff3cd"),
        (9.1, "US AQI +\nrecommendations", "#f8d7da"),
    ]
    for i, (x, label, color) in enumerate(stages):
        rect = FancyBboxPatch(
            (x, 1.2), 1.8, 1.6, boxstyle="round,pad=0.04",
            facecolor=color, edgecolor="#2c3436", linewidth=1,
        )
        ax.add_patch(rect)
        ax.text(x + 0.9, 2.0, label, ha="center", va="center", fontsize=9)
        if i < len(stages) - 1:
            ax.annotate("", xy=(stages[i + 1][0], 2.0), xytext=(x + 1.9, 2.0),
                        arrowprops=dict(arrowstyle="-|>", color="#2c3436", lw=1.5))

    ax.text(6, 0.35, "Lag protocol: input window ends T−2h → predicts T−1h → compared to Open-Meteo at T (live eval)",
            ha="center", fontsize=8, color=BRAND["muted"])
    return _save(fig, "inference_flow.png")


async def _run_forecast_snapshot(predictor: Predictor) -> dict:
    async with httpx.AsyncClient(headers={"User-Agent": "breathe-doc-assets/1.0"}) as client:
        window = await build_window(predictor, client)
    result = predictor.predict_from_raw(window.raw)
    phys = result["physical"]
    preds = []
    for i, city in enumerate(predictor.cities):
        coord = predictor.city_coords[i]
        pm25 = max(0.0, float(phys[i, 0]))
        preds.append({
            "city": city,
            "lat": coord["lat"],
            "lon": coord["lon"],
            "pm25": round(pm25, 2),
            "pm10": round(max(0.0, float(phys[i, 1])), 2),
            "no2": round(max(0.0, float(phys[i, 2])), 2),
        })
    return {"asof": window.asof, "predictions": preds, "model_version": predictor.model_version}


def plot_pm25_map(cities_with_coords: list[dict]) -> str:
    fig, ax = plt.subplots(figsize=(12, 8))
    ax.set_facecolor(BRAND["bg"])
    ax.set_xlim(-0.5, 10.5)
    ax.set_ylim(-0.5, 10.5)
    ax.set_aspect("equal")
    ax.axis("off")
    ax.set_title("Predicted PM2.5 — Geographic Distribution", fontweight="bold")

    pm25_vals = [c["pm25"] for c in cities_with_coords]
    max_pm = max(pm25_vals) or 1

    for c in cities_with_coords:
        x, y = _project_india(c["lat"], c["lon"])
        size = 30 + (c["pm25"] / max_pm) * 400
        color = plt.cm.YlOrRd(min(0.95, c["pm25"] / max_pm))
        ax.scatter(x, y, s=size, c=[color], alpha=0.75, edgecolors="#2c3436", linewidths=0.5)
        if c["pm25"] > 40 or c["pm25"] == max_pm:
            ax.text(x + 0.15, y, f"{c['city']}\n{c['pm25']:.0f}", fontsize=7)

    sm = plt.cm.ScalarMappable(cmap="YlOrRd", norm=plt.Normalize(0, max_pm))
    sm.set_array([])
    cbar = fig.colorbar(sm, ax=ax, fraction=0.03, pad=0.02)
    cbar.set_label("PM2.5 µg/m³")
    return _save(fig, "pm25_map.png")


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    out_dir = _ensure_dir()
    print(f"Generating assets → {out_dir}")

    predictor = Predictor(ARTIFACTS)

    paths = []
    paths.append(plot_architecture())
    paths.append(plot_spatial_graph(predictor))
    paths.append(plot_offline_r2())
    offline_path = os.path.join(out_dir, "offline_metrics.json")
    with open(offline_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "model_version": predictor.model_version,
                "description": "Offline R² on CPCB/vayu training hold-outs (not Open-Meteo).",
                "training_fit_end": "2024-12-31",
                "splits": {
                    "held_out_test": {
                        "label": "Chronological 15% test split within train window",
                        "metrics": OFFLINE_METRICS["held_out_test"],
                    },
                    "out_of_time_2025": {
                        "label": "2025 rows never used in gradient updates",
                        "metrics": OFFLINE_METRICS["out_of_time_2025"],
                    },
                },
                "onnx_parity_max_abs_error": 4e-7,
                "reproduce": [
                    "cd ml/training && inv test-external",
                    "cd ml/training && python scripts/test_model.py",
                ],
            },
            f,
            indent=2,
        )
    paths.append(offline_path)
    paths.append(plot_data_flow())

    print("Running live 2h-lag evaluation (Open-Meteo)…")
    eval_data = asyncio.run(run_eval())
    eval_path = os.path.join(out_dir, "live_eval_report.json")
    with open(eval_path, "w", encoding="utf-8") as f:
        json.dump(eval_data, f, indent=2)
    paths.append(eval_path)

    paths.append(plot_live_accuracy(eval_data))
    paths.append(plot_prediction_scatter(eval_data))
    paths.append(plot_forecast_bars(eval_data))

    # Forecast snapshot with coordinates for map
    print("Running live forecast snapshot…")
    forecast = asyncio.run(_run_forecast_snapshot(predictor))
    forecast_path = os.path.join(out_dir, "live_forecast_snapshot.json")
    with open(forecast_path, "w", encoding="utf-8") as f:
        json.dump(forecast, f, indent=2)
    paths.append(forecast_path)
    paths.append(plot_pm25_map(forecast["predictions"]))

    manifest = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "model_version": predictor.model_version,
        "assets": [
            os.path.relpath(p, REPO_ROOT).replace("\\", "/")
            for p in paths
            if p.endswith((".png", ".json"))
        ],
        "offline_metrics": OFFLINE_METRICS,
        "live_eval_summary": {
            "evaluated_at": eval_data["evaluated_at"],
            "window_end": eval_data["window_end"],
            "predicts_for": eval_data["model_predicts_for_hour"],
            "vs_current_overall_r2": eval_data["vs_current_overall"]["r2"],
            "vs_current_overall_mae": eval_data["vs_current_overall"]["mae"],
        },
    }
    manifest_path = os.path.join(out_dir, "manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    print("\nGenerated:")
    for p in paths:
        if p:
            print(f"  {p}")
    print(f"  {manifest_path}")
    print("Done.")


if __name__ == "__main__":
    main()
