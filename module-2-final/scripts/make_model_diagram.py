"""ER-диаграмма 20 таблиц DDS через graphviz."""
from __future__ import annotations

import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"

DOT = """digraph DDS {
  graph [rankdir=LR, splines=ortho, nodesep=0.25, ranksep=0.45, fontname="Helvetica"];
  node [shape=record, fontsize=9, fontname="Helvetica"];
  edge [fontsize=8, arrowhead=crow];
  subgraph cluster_hubs {
    label="Хабы (6)"; color="#d0e0ff"; style=filled;
    hub_region [label="hub_region\\nPK hk\\nBK regionkey"];
    hub_nation [label="hub_nation\\nPK hk\\nBK nationkey"];
    hub_customer [label="hub_customer\\nPK hk\\nBK custkey"];
    hub_supplier [label="hub_supplier\\nPK hk\\nBK suppkey"];
    hub_part [label="hub_part\\nPK hk\\nBK partkey"];
    hub_order [label="hub_order\\nPK hk\\nBK orderkey"];
  }
  subgraph cluster_links {
    label="Линки (6)"; color="#e0f0d0"; style=filled;
    lnk_nation_region [label="lnk_nation_region\\nnation_hk, region_hk"];
    lnk_customer_nation [label="lnk_customer_nation\\ncustomer_hk, nation_hk"];
    lnk_supplier_nation [label="lnk_supplier_nation\\nsupplier_hk, nation_hk"];
    lnk_order_customer [label="lnk_order_customer\\norder_hk, customer_hk"];
    lnk_part_supplier [label="lnk_part_supplier\\npart_hk, supplier_hk"];
    lnk_lineitem [label="lnk_lineitem\\norder_hk, part_hk, supplier_hk, linenumber"];
  }
  subgraph cluster_sats {
    label="Сателлиты (8)"; color="#ffe8cc"; style=filled;
    sat_region [label="sat_region\\nname, comment"];
    sat_nation [label="sat_nation\\nname, comment"];
    sat_customer [label="sat_customer\\nname, address, phone, acctbal, mktsegment, comment"];
    sat_supplier [label="sat_supplier\\nname, address, phone, acctbal, comment"];
    sat_part [label="sat_part\\nname, mfgr, brand, type, size, container, retailprice, comment"];
    sat_partsupp [label="sat_partsupp\\navailqty, supplycost, comment"];
    sat_order [label="sat_order\\norderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment"];
    sat_lineitem [label="sat_lineitem\\nquantity, extendedprice, discount, tax, returnflag, linestatus, shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment"];
  }
  lnk_nation_region -> hub_nation [label="1..1"];
  lnk_nation_region -> hub_region [label="1..1"];
  lnk_customer_nation -> hub_customer [label="1..1"];
  lnk_customer_nation -> hub_nation [label="1..1"];
  lnk_supplier_nation -> hub_supplier [label="1..1"];
  lnk_supplier_nation -> hub_nation [label="1..1"];
  lnk_order_customer -> hub_order [label="1..1"];
  lnk_order_customer -> hub_customer [label="1..1"];
  lnk_part_supplier -> hub_part [label="1..1"];
  lnk_part_supplier -> hub_supplier [label="1..1"];
  lnk_lineitem -> hub_order [label="1..1"];
  lnk_lineitem -> hub_part [label="1..1"];
  lnk_lineitem -> hub_supplier [label="1..1"];
  lnk_lineitem -> lnk_part_supplier [label="пара"];
  sat_region -> hub_region [label="1..1"];
  sat_nation -> hub_nation [label="1..1"];
  sat_customer -> hub_customer [label="1..1"];
  sat_supplier -> hub_supplier [label="1..1"];
  sat_part -> hub_part [label="1..1"];
  sat_partsupp -> lnk_part_supplier [label="1..1"];
  sat_order -> hub_order [label="1..1"];
  sat_lineitem -> lnk_lineitem [label="1..1"];
}
"""


def main() -> int:
    DOCS.mkdir(parents=True, exist_ok=True)
    dot_path = DOCS / "model.dot"
    dot_path.write_text(DOT, encoding="utf-8")
    try:
        subprocess.run(["dot", "-Tsvg", str(dot_path), "-o", str(DOCS / "model.svg")], check=True)
        subprocess.run(["dot", "-Tpng", str(dot_path), "-o", str(DOCS / "model.png")], check=True)
        print("Записано: docs/model.dot, docs/model.svg, docs/model.png")
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        print(f"WARN: graphviz недоступен, оставлен model.dot: {exc}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
