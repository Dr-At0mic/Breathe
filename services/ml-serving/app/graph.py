"""City spatial graph for admin visualization (matches training graph_builder)."""

from __future__ import annotations

import math
from typing import Any


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlam = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dlam / 2) ** 2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def build_graph_json(
    city_coords: list[dict],
    distance_threshold_km: float = 1500.0,
    top_k_neighbors: int = 3,
) -> dict[str, Any]:
    n = len(city_coords)
    dist = [[0.0] * n for _ in range(n)]
    for i in range(n):
        for j in range(n):
            if i != j:
                dist[i][j] = haversine_km(
                    city_coords[i]["lat"], city_coords[i]["lon"],
                    city_coords[j]["lat"], city_coords[j]["lon"],
                )

    flat = [d for row in dist for d in row if d > 0]
    sigma = sum(flat) / len(flat) if flat else 500.0

    edges: list[tuple[int, int]] = []
    weights: list[float] = []

    for i in range(n):
        for j in range(n):
            if i == j:
                continue
            d = dist[i][j]
            if d <= distance_threshold_km:
                w = math.exp(-(d ** 2) / (2 * sigma ** 2))
                edges.append((i, j))
                weights.append(w)

    # k-NN for isolated nodes
    connected = {i for e in edges for i in e}
    for i in range(n):
        if i not in connected:
            neighbors = sorted(range(n), key=lambda j: dist[i][j] if j != i else 1e9)[:top_k_neighbors]
            for j in neighbors:
                if i != j:
                    d = dist[i][j]
                    w = math.exp(-(d ** 2) / (2 * sigma ** 2))
                    edges.append((i, j))
                    weights.append(w)

    # self loops
    for i in range(n):
        edges.append((i, i))
        weights.append(1.0)

    nodes = [
        {
            "id": i,
            "name": c.get("name", f"city_{i}"),
            "lat": c["lat"],
            "lon": c["lon"],
        }
        for i, c in enumerate(city_coords)
    ]
    links = [
        {"source": s, "target": t, "weight": round(w, 4), "distance_km": round(dist[s][t], 1)}
        for (s, t), w in zip(edges, weights)
        if s != t
    ]
    return {
        "nodes": nodes,
        "links": links,
        "params": {
            "distance_threshold_km": distance_threshold_km,
            "top_k_neighbors": top_k_neighbors,
            "sigma_km": round(sigma, 1),
        },
    }
