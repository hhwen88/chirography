#!/usr/bin/env python3
"""生成 App 内置的笔顺数据（构建产物已提交，正常运行 App 不需要执行本脚本）。

数据来源：
  1. 常用字范围：GB2312 一级字库（3755 字），取前 3500 字。
  2. 笔顺中线：hanzi-writer-data 2.0.1（npm），源自 Make Me A Hanzi /
     Arphic Technology，许可证见 Chirography/Resources/StrokeData/ARPHICPL.TXT。

执行方式：
  npm pack hanzi-writer-data@2.0.1
  tar -xzf hanzi-writer-data-2.0.1.tgz
  python3 Scripts/generate_stroke_data.py ./package

输出：Chirography/Resources/StrokeData/stroke_data.json
坐标格式：{"字": [[[x,y], ...], ...]}，x/y 为 0~1000 的整数（原 1024 网格等比缩放）。
"""
import json
import math
import os
import sys

SRC = sys.argv[1] if len(sys.argv) > 1 else "package"
OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "Chirography", "Resources", "StrokeData", "stroke_data.json",
)


def common_chars(limit=3500):
    chars = []
    for high in range(0xB0, 0xD8):
        for low in range(0xA1, 0xFF):
            try:
                chars.append(bytes([high, low]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    return list(dict.fromkeys(chars))[:limit]


def rdp(points, eps):
    if len(points) <= 2:
        return points
    x1, y1 = points[0]
    x2, y2 = points[-1]
    dx, dy = x2 - x1, y2 - y1
    norm = math.hypot(dx, dy)
    worst, index = -1.0, 0
    for i, (x, y) in enumerate(points[1:-1], 1):
        if norm == 0:
            dist = math.hypot(x - x1, y - y1)
        else:
            dist = abs(dy * x - dx * y + x2 * y1 - y2 * x1) / norm
        if dist > worst:
            worst, index = dist, i
    if worst <= eps:
        return [points[0], points[-1]]
    return rdp(points[:index + 1], eps)[:-1] + rdp(points[index:], eps)


def compress(points, max_points=12, eps=10):
    pts = rdp(points, eps)
    if len(pts) > max_points:
        step = (len(pts) - 1) / (max_points - 1)
        pts = [pts[round(i * step)] for i in range(max_points)]
    return [[round(x * 1000 / 1024), round(y * 1000 / 1024)] for x, y in pts]


def main():
    result = {}
    for ch in common_chars():
        path = os.path.join(SRC, ch + ".json")
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        strokes = [compress(m) for m in data.get("medians", []) if len(m) >= 2]
        if strokes:
            result[ch] = strokes
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
    print(f"生成 {len(result)} 字，{os.path.getsize(OUT)} 字节 -> {OUT}")


if __name__ == "__main__":
    main()
