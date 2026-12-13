"""Текстовые мутации X5: каждая ломает ровно одно свойство загрузчика."""
from __future__ import annotations

import pathlib


def section_span(text: str, section: str) -> tuple[int, int]:
    marker = f"-- ==== {section} ===="
    start = text.find(marker)
    if start < 0:
        raise ValueError(f"нет секции {section}")
    end = text.find("-- ==== ", start + len(marker))
    return start, len(text) if end < 0 else end


def mutate_section(text: str, section: str, old: str, new: str) -> str:
    start, end = section_span(text, section)
    block = text[start:end]
    if old not in block:
        raise ValueError(f"в секции {section} нет фрагмента для мутации")
    return text[:start] + block.replace(old, new, 1) + text[end:]


def build(text: str, mutation: str) -> str:
    if mutation == "lineitem_hash_without_linenumber":
        return mutate_section(
            text,
            "sql/50_links/15_lnk_lineitem.sql",
            "           CAST(length(to_utf8(CAST(l.linenumber AS varchar))) AS varchar), ':', CAST(l.linenumber AS varchar)\n",
            "",
        )
    if mutation == "lineitem_filter_by_shipdate":
        return mutate_section(
            text,
            "sql/30_stage/21_load_lineitem.sql",
            "WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'\n"
            "   OR orderkey IN (SELECT orderkey FROM postgresql.stg.orders)",
            "WHERE shipdate = (SELECT batch_date FROM postgresql.stg.run_context)",
        )
    if mutation == "partsupp_join_by_partkey":
        return mutate_section(
            text,
            "sql/80_demo/10_profit_q9.sql",
            "ON lps.part_hk = li.part_hk AND lps.supplier_hk = li.supplier_hk",
            "ON lps.part_hk = li.part_hk",
        )
    if mutation == "hashdiff_across_history":
        return mutate_section(
            text,
            "sql/60_sats/15_sat_partsupp.sql",
            "WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff",
            "WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.sat_partsupp x "
            "WHERE x.parent_hk = h.parent_hk AND x.hashdiff = h.hashdiff)",
        )
    if mutation == "exclude_customer_without_orders":
        return mutate_section(
            text,
            "sql/30_stage/22_load_customer.sql",
            "WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'\n   OR custkey IN",
            "WHERE custkey IN",
        )
    raise ValueError(f"неизвестная мутация: {mutation}")
