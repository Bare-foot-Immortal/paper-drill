# -*- coding: utf-8 -*-
"""选项行裁切检测工具（v1.3.4 回归验证用）。

背景：``OptionRow`` 是自绘控件，行高由 ``heightForWidth()`` 决定、文字由
``paintEvent()`` 画。只要两者的"文字可用宽度"不一致，长度落在折行临界点的选项
就会出现"量出 1 行、画出 2 行"，第二行被裁掉半截（v1.3.3 及更早的实现里差 23px）。

本工具把若干条长选项按 ``heightForWidth`` 的紧凑高度堆叠成控件栈，再逐条比较
"实际行高"与"按绘制宽度排版所需高度"，从而在不用肉眼盯截图的情况下抓出裁切。

用法（项目根目录）::

    .venv\\Scripts\\python.exe tools\\probe_option_text_clip.py --width 485
    .venv\\Scripts\\python.exe tools\\probe_option_text_clip.py --sweep
    .venv\\Scripts\\python.exe tools\\probe_option_text_clip.py --sweep --platform offscreen

``--platform windows``（默认）加载系统字体，度量与真实窗口一致，因此"是否裁切"
的结论可直接对照用户截图；窗口用 ``WA_DontShowOnScreen``，不会弹出来。
``offscreen`` 平台没有字体库（文字画成方框），但折行几何仍然可用，适合 CI。

退出码：0 = 未发现裁切；1 = 发现整行级裁切（可用于 CI 守门）。

输出：``build\\probe_option_clip\\*.png``（如需人工比对）。
"""
from __future__ import annotations

import argparse
import math
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT / "src") not in sys.path:
    sys.path.insert(0, str(ROOT / "src"))

from PySide6.QtCore import Qt  # noqa: E402
from PySide6.QtWidgets import QApplication, QVBoxLayout, QWidget  # noqa: E402

from paperdrill.ui.theme import DARK  # noqa: E402
from paperdrill.ui.widgets import OptionRow  # noqa: E402

# 与用户反馈截图同类的长选项（含全角标点、上标、数字与单位）
TEXTS = [
    "连续浇筑超过1000立方米时，每200立方米取样不得少于一次",
    "每上1个台班制作一组100mm³试件，取样不得少于一",
    "每上1个台班制作一组100mm³试件，取样不得少于一",
    "每次取样应至少留置三组试件，其中一组应在标准养护条件下养护",
    "每拌制100盘且不超过100立方米时，取样不得少于一次",
]


def required_height(row: OptionRow) -> float:
    """该行文字按绘制宽度排版后，行高至少要多少（不含抗取整余量）。"""
    return math.ceil(row.text_height(row.width()) + row.theme.space_md * 2)


def clipped(rows: "list[OptionRow]") -> "list[str]":
    return [f"{row.letter}({row.height()}<{required_height(row)})"
            for row in rows if row.height() < required_height(row)]


def build_stack(app: QApplication, width: int) -> "tuple[QWidget, list[OptionRow]]":
    """把 5 条长选项堆成控件栈，并把容器高度收紧到各行 hfw 之和。"""
    host = QWidget()
    host.setAttribute(Qt.WA_DontShowOnScreen, True)
    layout = QVBoxLayout(host)
    layout.setContentsMargins(0, 0, 0, 0)
    layout.setSpacing(8)
    rows: "list[OptionRow]" = []
    for i, text in enumerate(TEXTS):
        row = OptionRow("ABCDE"[i], text, DARK)
        layout.addWidget(row)
        rows.append(row)
    host.resize(width, 1)
    host.show()
    app.processEvents()
    needed = sum(row.height_for_width(row.width()) for row in rows) + 8 * (len(rows) - 1)
    host.resize(width, needed)
    app.processEvents()
    return host, rows


def main(argv: "list[str] | None" = None) -> int:
    parser = argparse.ArgumentParser(description="检测选项文字是否会被裁切")
    parser.add_argument("--width", type=int, default=485, help="控件栈宽度（默认 485）")
    parser.add_argument("--sweep", action="store_true",
                        help="在 320–900px 之间每 5px 扫一遍，只输出汇总")
    parser.add_argument("--out", default=str(ROOT / "build" / "probe_option_clip"),
                        help="截图输出目录")
    parser.add_argument("--platform", default="", choices=["", "windows", "offscreen"],
                        help="Qt 平台插件（默认 windows；offscreen 无字体，仅供 CI 几何检查）")
    args = parser.parse_args(argv)

    if args.platform:
        os.environ["QT_QPA_PLATFORM"] = args.platform
    else:
        os.environ.setdefault("QT_QPA_PLATFORM", "windows")

    app = QApplication.instance() or QApplication([])
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    print(f"platform = {app.platformName()}")

    if args.sweep:
        bad_widths: "list[tuple[int, list[str]]]" = []
        for width in range(320, 901, 5):
            host, rows = build_stack(app, width)
            hits = clipped(rows)
            if hits:
                bad_widths.append((width, hits))
            host.deleteLater()
        print(f"扫描 320–900px（每 5px）：{len(bad_widths)} 个宽度会裁掉整行")
        for width, hits in bad_widths[:10]:
            print(f"  {width}px -> {hits}")
        if len(bad_widths) > 10:
            print(f"  ……其余 {len(bad_widths) - 10} 个宽度略")
        return 1 if bad_widths else 0

    host, rows = build_stack(app, args.width)
    print(f"== 控件栈宽度 {args.width} ==")
    for row in rows:
        need = required_height(row)
        flag = "  <-- 裁切" if row.height() < need else ""
        print(f"{row.letter}: width={row.width()} height={row.height()} "
              f"text_area={row.text_area_width()} need={need}{flag}")
    hits = clipped(rows)
    shot = out_dir / f"option_rows_{args.width}.png"
    host.grab().save(str(shot))
    print("裁切行：", hits or "无")
    print("截图：", shot)
    return 1 if hits else 0


if __name__ == "__main__":
    raise SystemExit(main())
