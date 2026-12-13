"""Управляемая ER-диаграмма DDS: SVG + PNG без плавающих меток Graphviz."""
from __future__ import annotations

import pathlib
import subprocess
import sys
from html import escape

ROOT = pathlib.Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
WIDTH = 1760
HEIGHT = 1060

INK = "#1f2937"
MUTED = "#6b7280"
BLUE = "#2563eb"
GREEN = "#15803d"

HUBS = [
    ("hub_region", "regionkey", 130),
    ("hub_nation", "nationkey", 270),
    ("hub_customer", "custkey", 410),
    ("hub_supplier", "suppkey", 550),
    ("hub_part", "partkey", 690),
    ("hub_order", "orderkey", 830),
]

HUB_SATS = [
    ("sat_region", "hub_region", ["name, comment"], 130, 74),
    ("sat_nation", "hub_nation", ["name, comment"], 270, 74),
    ("sat_customer", "hub_customer", ["name, address, phone, acctbal", "mktsegment, comment"], 410, 94),
    ("sat_supplier", "hub_supplier", ["name, address, phone, acctbal, comment"], 550, 94),
    ("sat_part", "hub_part", ["name, mfgr, brand, type, size", "container, retailprice, comment"], 690, 94),
    ("sat_order", "hub_order", ["orderstatus, totalprice, orderdate", "orderpriority, clerk, shippriority, comment"], 830, 94),
]

LINKS = [
    {"name": "lnk_nation_region", "unique": "UNIQUE(nation_hk)", "y": 100, "rows": [
        ("nation_hk", "hub_nation", "1..1"), ("region_hk", "hub_region", "1..N")]},
    {"name": "lnk_customer_nation", "unique": "UNIQUE(customer_hk)", "y": 232, "rows": [
        ("customer_hk", "hub_customer", "1..1"), ("nation_hk", "hub_nation", "1..N")]},
    {"name": "lnk_supplier_nation", "unique": "UNIQUE(supplier_hk)", "y": 364, "rows": [
        ("supplier_hk", "hub_supplier", "1..1"), ("nation_hk", "hub_nation", "1..N")]},
    {"name": "lnk_order_customer", "unique": "UNIQUE(order_hk)", "y": 496, "rows": [
        ("order_hk", "hub_order", "1..1"), ("customer_hk", "hub_customer", "1..N")]},
    {"name": "lnk_part_supplier", "unique": "UNIQUE(part_hk, supplier_hk)", "y": 628, "rows": [
        ("part_hk", "hub_part", "1..N"), ("supplier_hk", "hub_supplier", "1..N")]},
    {"name": "lnk_lineitem", "unique": "UNIQUE(order_hk, linenumber)", "y": 770, "rows": [
        ("order_hk", "hub_order", "1..N"), ("part_hk", "hub_part", "1..N"),
        ("supplier_hk", "hub_supplier", "1..N"), ("(part_hk, supplier_hk)", "lnk_part_supplier", "1..N")]},
]

LINK_SATS = [
    ("sat_partsupp", "lnk_part_supplier", ["availqty, supplycost, comment"], 640, 76),
    ("sat_lineitem", "lnk_lineitem",
     ["quantity, extendedprice, discount, tax", "returnflag, linestatus, shipdate, commitdate",
      "receiptdate, shipinstruct, shipmode, comment"], 770, 110),
]


def text(x: int, y: int, value: str, size: int = 11, weight: str = "normal",
         anchor: str = "start", fill: str = INK) -> str:
    return (f'<text x="{x}" y="{y}" font-family="Helvetica,Arial,sans-serif" '
            f'font-size="{size}" font-weight="{weight}" text-anchor="{anchor}" fill="{fill}">'
            f'{escape(value)}</text>')


def rect(x: int, y: int, w: int, h: int, fill: str, stroke: str, rx: int = 10, opacity: float = 1.0) -> str:
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" '
            f'fill="{fill}" stroke="{stroke}" fill-opacity="{opacity}"/>')


def box(x: int, y: int, w: int, h: int, title: str, lines: list[str], fill: str, stroke: str) -> list[str]:
    parts = [rect(x, y, w, h, fill, stroke)]
    parts.append(text(x + 12, y + 22, title, 12, "bold"))
    for i, line in enumerate(lines):
        parts.append(text(x + 12, y + 42 + i * 17, line, 10, fill=INK))
    return parts


def group(x: int, y: int, w: int, h: int, title: str, fill: str, stroke: str) -> list[str]:
    return [rect(x, y, w, h, fill, stroke, 14, 0.55),
            text(x + 14, y + 22, title, 13, "bold")]


def badge(x: int, y: int, value: str, color: str) -> list[str]:
    return [rect(x, y - 12, 48, 18, "#ffffff", color, 5),
            text(x + 24, y + 2, value, 9, "bold", "middle", color)]


def curve(x1: int, y1: int, x2: int, y2: int, color: str, marker: str) -> str:
    return (f'<path d="M {x1} {y1} C {x1 + 85} {y1}, {x2 - 85} {y2}, {x2} {y2}" '
            f'fill="none" stroke="{color}" stroke-width="1.35" marker-end="url(#{marker})"/>')


def line(x1: int, y1: int, x2: int, y2: int, color: str, marker: str) -> str:
    return (f'<path d="M {x1} {y1} L {x2} {y2}" fill="none" stroke="{color}" '
            f'stroke-width="1.35" marker-end="url(#{marker})"/>')


def build_svg() -> str:
    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{HEIGHT}" '
        f'viewBox="0 0 {WIDTH} {HEIGHT}">',
        '<rect width="100%" height="100%" fill="#ffffff"/>',
        '<defs>',
        '<marker id="arrow-gray" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto">'
        '<path d="M0,0 L9,4.5 L0,9 z" fill="#4b5563"/></marker>',
        '<marker id="arrow-blue" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto">'
        f'<path d="M0,0 L9,4.5 L0,9 z" fill="{BLUE}"/></marker>',
        '<marker id="arrow-green" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto">'
        f'<path d="M0,0 L9,4.5 L0,9 z" fill="{GREEN}"/></marker>',
        '</defs>',
        text(20, 30, "DDS: 6 хабов · 6 линков · 8 сателлитов", 20, "bold"),
        text(20, 50, "TPC-H tiny · 20 таблиц · стрелка ведёт от родителя к зависимой таблице",
             11, fill=MUTED),
    ]

    parts += group(10, 60, 320, 870, "Сателлиты хабов (6)", "#fff7ed", "#fdba74")
    parts += group(350, 60, 260, 870, "Хабы (6)", "#eff6ff", "#93c5fd")
    parts += group(830, 60, 440, 900, "Линки (6)", "#f0fdf4", "#86efac")
    parts += group(1290, 570, 440, 390, "Сателлиты линков (2)", "#fff7ed", "#fdba74")

    hub_y = {name: y for name, _, y in HUBS}

    # Колонка хабов.
    for name, bk, y in HUBS:
        parts += box(365, y - 30, 230, 60, name, [f"PK hk  ·  BK {bk}"], "#dbeafe", "#60a5fa")

    # Сателлиты хабов: короткие связи влево.
    for name, parent, lines, center, height in HUB_SATS:
        top = center - height // 2
        parts += box(25, top, 290, height, name, lines, "#ffedd5", "#fb923c")
        parts.append(line(365, center, 315, center, MUTED, "arrow-gray"))
        parts.append(rect(326, center - 14, 28, 16, "#ffffff", "#ffffff", 3))
        parts.append(text(340, center - 2, "1..N", 9, "bold", "middle", MUTED))

    # Линки и строки FK. Кардинальность стоит в строке FK; линия входит слева.
    link_centers: dict[str, int] = {}
    for link in LINKS:
        x, y, w = 845, link["y"], 410
        height = 62 + 24 * len(link["rows"]) + 8
        link_centers[link["name"]] = y + height // 2
        parts.append(rect(x, y, w, height, "#dcfce7", "#4ade80"))
        parts.append(text(x + 12, y + 22, link["name"], 12, "bold"))
        parts.append(text(x + 12, y + 38, link["unique"], 9, fill=MUTED))
        for idx, (fk, parent, card) in enumerate(link["rows"]):
            row_y = y + 62 + idx * 24
            color = BLUE if card == "1..1" else MUTED
            parts += badge(x + 10, row_y, card, color)
            parts.append(text(x + 68, row_y + 4, f"{fk} → {parent}", 10, fill=INK))
            if parent in hub_y:
                parts.append(curve(595, hub_y[parent], x, row_y, color,
                                   "arrow-blue" if card == "1..1" else "arrow-gray"))

    # Связь пары с позицией: обе таблицы в колонке линков.
    parts.append(line(1050, 746, 1050, 770, GREEN, "arrow-green"))
    parts.append(text(1062, 762, "1..N", 9, "bold", fill=GREEN))

    # Сателлиты линков: короткие связи вправо.
    for name, parent, lines, center, height in LINK_SATS:
        top = center - height // 2
        parts += box(1320, top, 390, height, name, lines, "#ffedd5", "#fb923c")
        parent_center = link_centers[parent]
        parts.append(curve(1255, parent_center, 1320, center, GREEN, "arrow-green"))
        parts.append(rect(1275, (parent_center + center) // 2 - 14, 30, 16, "#ffffff", "#ffffff", 3))
        parts.append(text(1290, (parent_center + center) // 2 - 2, "1..N", 9, "bold", "middle", GREEN))

    # Легенда.
    parts.append(rect(10, 960, 1730, 82, "#f9fafb", "#e5e7eb", 8))
    parts.append(text(26, 984, "Обозначения", 12, "bold"))
    parts.append(line(160, 979, 205, 979, BLUE, "arrow-blue"))
    parts.append(text(214, 984, "1..1 — не более одной связи (UNIQUE)", 10))
    parts.append(line(535, 979, 580, 979, MUTED, "arrow-gray"))
    parts.append(text(589, 984, "1..N — одна или много строк/версий у родителя", 10))
    parts.append(line(980, 979, 1025, 979, GREEN, "arrow-green"))
    parts.append(text(1034, 984, "1..N — сателлит хранит версии", 10))
    parts.append(text(26, 1010, "Линки соединяют хабы; кардинальность указана в строке FK. "
                                "Сателлиты ссылаются на одного родителя и хранят историю версий.",
                      10, fill=MUTED))
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


def main() -> int:
    DOCS.mkdir(parents=True, exist_ok=True)
    svg_path = DOCS / "model.svg"
    png_path = DOCS / "model.png"
    svg_path.write_text(build_svg(), encoding="utf-8")
    try:
        subprocess.run(["rsvg-convert", "-f", "png", "-o", str(png_path), str(svg_path)], check=True)
        print("Записано: docs/model.svg, docs/model.png")
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        print(f"WARN: rsvg-convert недоступен, обновлён только SVG: {exc}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
