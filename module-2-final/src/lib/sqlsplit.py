"""Разбор SQL-скрипта на отдельные операторы.

Trino REST принимает один оператор за запрос, поэтому сдаваемый файл нужно
резать по ';' вне строк, идентификаторов, комментариев и dollar-quoted блоков.
Секция берётся из ближайшего маркера '-- ==== ... ===='.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

MARKER = re.compile(r"^\s*--\s*====\s*(.+?)\s*====\s*$")


@dataclass
class Statement:
    text: str
    ordinal: int
    section: str
    start_line: int


def _sections(text: str) -> list[tuple[int, str]]:
    """Позиции маркеров секций (offset, имя) вне строк и комментариев."""
    result: list[tuple[int, str]] = []
    i = 0
    n = len(text)
    line_start = True
    while i < n:
        ch = text[i]
        if ch == "\n":
            line_start = True
            i += 1
            continue
        if line_start:
            end = text.find("\n", i)
            line = text[i:] if end == -1 else text[i:end]
            m = MARKER.match(line)
            if m:
                result.append((i, m.group(1)))
                i = n if end == -1 else end
                line_start = True
                continue
        line_start = False
        if ch == "'":
            i += 1
            while i < n:
                if text[i] == "'":
                    if i + 1 < n and text[i + 1] == "'":
                        i += 2
                        continue
                    i += 1
                    break
                i += 1
            continue
        if ch == '"':
            i += 1
            while i < n:
                if text[i] == '"':
                    if i + 1 < n and text[i + 1] == '"':
                        i += 2
                        continue
                    i += 1
                    break
                i += 1
            continue
        if text.startswith("--", i):
            end = text.find("\n", i)
            i = n if end == -1 else end
            continue
        if text.startswith("/*", i):
            end = text.find("*/", i + 2)
            i = n if end == -1 else end + 2
            continue
        i += 1
    return result


def split_statements(text: str) -> list[Statement]:
    sections = _sections(text)
    statements: list[Statement] = []
    buf: list[str] = []
    start = 0
    line = 1
    statement_line = 1
    i = 0
    n = len(text)

    def section_at(offset: int) -> str:
        name = ""
        for marker_offset, marker_name in sections:
            if marker_offset <= offset:
                name = marker_name
            else:
                break
        return name

    def flush(end: int) -> None:
        nonlocal buf, start, statement_line
        raw = "".join(buf)
        cleaned = raw.strip()
        if cleaned and cleaned != ";":
            statements.append(
                Statement(
                    text=cleaned.rstrip(";").strip(),
                    ordinal=len(statements) + 1,
                    section=section_at(start),
                    start_line=statement_line,
                )
            )
        buf = []
        start = end + 1
        statement_line = line

    while i < n:
        ch = text[i]
        if ch == "\n":
            line += 1
            buf.append(ch)
            i += 1
            continue
        if not "".join(buf).strip():
            statement_line = line
        if ch == "'":
            buf.append(ch)
            i += 1
            while i < n:
                buf.append(text[i])
                if text[i] == "'":
                    if i + 1 < n and text[i + 1] == "'":
                        buf.append(text[i + 1])
                        i += 2
                        continue
                    i += 1
                    break
                if text[i] == "\n":
                    line += 1
                i += 1
            continue
        if ch == '"':
            buf.append(ch)
            i += 1
            while i < n:
                buf.append(text[i])
                if text[i] == '"':
                    if i + 1 < n and text[i + 1] == '"':
                        buf.append(text[i + 1])
                        i += 2
                        continue
                    i += 1
                    break
                if text[i] == "\n":
                    line += 1
                i += 1
            continue
        if text.startswith("--", i):
            end = text.find("\n", i)
            end = n if end == -1 else end
            buf.append(text[i:end])
            i = end
            continue
        if text.startswith("/*", i):
            end = text.find("*/", i + 2)
            end = n if end == -1 else end + 2
            buf.append(text[i:end])
            i = end
            continue
        if ch == "$":
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] == "_"):
                j += 1
            if j < n and text[j] == "$":
                tag = text[i : j + 1]
                end = text.find(tag, j + 1)
                if end == -1:
                    buf.append(text[i:])
                    i = n
                else:
                    chunk = text[i : end + len(tag)]
                    buf.append(chunk)
                    line += chunk.count("\n")
                    i = end + len(tag)
                continue
        if ch == ";":
            flush(i)
            i += 1
            continue
        buf.append(ch)
        i += 1
    if "".join(buf).strip():
        flush(n)
    return statements
