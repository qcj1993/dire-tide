#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
llm.py —— 和本地模型（127.0.0.1:8080, flash-next）对话的唯一入口。

要点（吃过亏总结出来的）：
  · 默认关思考：开着 thinking 会吃掉输出预算，代码被截断
  · 明确要求"只输出代码"，并自动剥掉 ``` 围栏
  · 被截断（finish_reason=length）当一等公民报出来，不装作成功
  · --check 走 Godot 解析校验，语法错直接把带行号的报错打回去

用法：
  python tools/llm.py --prompt prompts/fx.md --out scripts/fx.gd [--budget 16000] [--think]
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

URL = "http://127.0.0.1:8080/v1/chat/completions"
MODEL = "flash-next"
GODOT = r"C:\tools\godot\Godot_v4.3-stable_win64_console.exe"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def call(messages, budget, think, temperature=0.45):
    body = {
        "model": MODEL,
        "messages": messages,
        "max_tokens": budget,
        "temperature": temperature,
    }
    if not think:
        body["chat_template_kwargs"] = {"enable_thinking": False}
    req = urllib.request.Request(
        URL, data=json.dumps(body).encode("utf-8"),
        headers={"Content-Type": "application/json", "Authorization": "Bearer local"},
    )
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=900) as r:
        d = json.loads(r.read().decode("utf-8"))
    msg = d["choices"][0]["message"]
    return {
        "text": msg.get("content") or "",
        "finish": d["choices"][0].get("finish_reason"),
        "usage": d.get("usage", {}),
        "secs": round(time.time() - t0, 1),
    }


def strip_fence(text):
    """剥掉 ```lang ... ``` 围栏，保留其中的代码。"""
    m = re.search(r"```[a-zA-Z0-9_+-]*\s*\n(.*?)```", text, re.S)
    if m:
        return m.group(1)
    # 没有闭合围栏（被截断）时，取第一个围栏之后的内容
    m = re.search(r"```[a-zA-Z0-9_+-]*\s*\n(.*)$", text, re.S)
    return m.group(1) if m else text


def gd_check(path):
    """用 Godot 做语法解析校验；返回 (ok, 报错文本)。"""
    p = subprocess.run(
        [GODOT, "--headless", "--path", ROOT, "--check-only", "--script", path],
        capture_output=True, text=True, timeout=180,
    )
    out = (p.stdout or "") + (p.stderr or "")
    bad = [ln for ln in out.splitlines() if "ERROR" in ln or "Parse Error" in ln]
    return (p.returncode == 0 and not bad), "\n".join(bad[:12])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--prompt", required=True, help="提示词文件")
    ap.add_argument("--out", required=True, help="产出文件")
    ap.add_argument("--budget", type=int, default=16000)
    ap.add_argument("--think", action="store_true")
    ap.add_argument("--retries", type=int, default=2)
    ap.add_argument("--rounds", type=int, default=1, help="连续生成几个不同文件（同一提示词内编号）")
    a = ap.parse_args()

    sysmsg = os.path.join(ROOT, "prompts", "SYSTEM.md")
    base = [{"role": "system", "content": open(sysmsg, encoding="utf-8").read()}] if os.path.exists(sysmsg) else []
    prompt = open(os.path.join(ROOT, a.prompt), encoding="utf-8").read()

    tries = 0
    while True:
        tries += 1
        print("→ 请求 %s（第 %d 次）" % (MODEL, tries))
        r = call(base + [{"role": "user", "content": prompt}], a.budget, a.think)
        print("← %ss  completion=%s  finish=%s" % (
            r["secs"], r["usage"].get("completion_tokens"), r["finish"]))
        code = strip_fence(r["text"]).strip()

        if r["finish"] == "length":
            print("[FAIL] 输出被截断（finish=length），这段任务太大，需要拆分")
            return 2
        if not code:
            print("[FAIL] 空输出")
            return 3

        outp = os.path.join(ROOT, a.out)
        os.makedirs(os.path.dirname(outp), exist_ok=True)
        with open(outp, "w", encoding="utf-8") as f:
            f.write(code + "\n")
        print("[WRITE] %s  %d 行" % (a.out, code.count("\n") + 1))

        ok, err = gd_check(outp)
        if ok:
            print("[PASS] Godot 解析通过")
            return 0
        print("[FAIL] 解析报错：\n" + err)
        if tries > a.retries:
            return 4
        prompt = prompt + "\n\n你上一次的代码有这些报错，请只修这些，重新输出完整文件：\n" + err


if __name__ == "__main__":
    sys.exit(main())
