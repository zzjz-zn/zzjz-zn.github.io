#!/usr/bin/env python3
"""狗狗打工屋 · 页面渲染。纯标准库。"""

import calendar
import html
import json
import re
from datetime import date, datetime
from pathlib import Path

import news
import store
import weather

TAB_LABEL = {"todo": "待办", "done": "已完成", "ignored": "忽略"}
TAB_ORDER = ["todo", "done", "ignored"]
SHOW_MAX = 4

WEEK = ["一", "二", "三", "四", "五", "六", "日"]


def esc(s):
    return html.escape(str(s))


def render_tabs(active, cnt):
    out = []
    for t in TAB_ORDER:
        cls = "tab on" if t == active else "tab"
        out.append(
            '<a class="%s" href="#" data-tab="%s">%s %d</a>'
            % (cls, t, TAB_LABEL[t], len(cnt[t]))
        )
    return "\n".join(out)


def render_rows(items, status, tab, page=0, static=False):
    if not items:
        tip = {
            "todo": "没有待办。跟我说一句，我就记上。",
            "done": "还没有完成的。",
            "ignored": "没有忽略的。",
        }[status]
        return '<div class="empty">%s</div>' % tip

    rows = []
    for i, it in enumerate(items):
        rows.append('<tr><td class="tx">%s</td></tr>' % esc(it["text"]))

    nav = (
        '<div class="more">'
        '<a href="#" class="pg" data-dir="-1">← 前 4 条</a>'
        '<span class="pn"></span>'
        '<a href="#" class="pg" data-dir="1">后 4 条 →</a>'
        "</div>"
    )
    return '<table class="list">%s</table>%s' % ("".join(rows), nav)


def render_panes(active, cnt, page=0, static=False):
    out = []
    for t in TAB_ORDER:
        cls = "pane on" if t == active else "pane"
        out.append(
            '<div class="%s" data-pane="%s">%s</div>'
            % (cls, t, render_rows(cnt[t], t, active, page, static))
        )
    return "\n".join(out)


def render_calendar(today):
    cal = calendar.Calendar(firstweekday=0)
    head = "".join("<th>%s</th>" % w for w in WEEK)
    body = []
    for week in cal.monthdatescalendar(today.year, today.month):
        cells = []
        for d in week:
            if d.month != today.month:
                cells.append('<td class="off"></td>')
                continue
            cls = []
            if d == today:
                cls.append("today")
            if d.weekday() >= 5:
                cls.append("wk")
            cells.append(
                '<td%s>%d</td>'
                % (' class="%s"' % " ".join(cls) if cls else "", d.day)
            )
        body.append("<tr>%s</tr>" % "".join(cells))
    return '<table class="cal"><tr>%s</tr>%s</table>' % (head, "".join(body))


def render_news():
    items = news.get_news(4)
    if not items:
        return '<div class="empty">资讯暂时取不到，晚点再看。</div>'
    out = []
    for it in items:
        t = it["title"]
        if len(t) > 30:
            t = t[:29] + "…"
        out.append(
            '<div class="n"><span class="tm">%s</span><span class="tt">%s</span></div>'
            % (esc(it.get("date", "")), esc(t))
        )
    return "".join(out)


OFF_HOUR = 18


def render(tab="todo", refresh_seconds=600, page=0, owner="", repo="", static=False):
    if tab not in TAB_LABEL:
        tab = "todo"
    page = max(0, int(page))
    cnt = store.counts()
    now = datetime.now()
    today = date.today()

    total = len(cnt["todo"]) + len(cnt["done"]) + len(cnt["ignored"])
    done_n = len(cnt["done"])
    pct = int(round(done_n * 100.0 / total)) if total else 0

    dog, dog_idx = store.current_dog(now)
    dog_list = store.dogs()

    tokens = {
        "{{DOG_IMG}}": "assets/dogs/%s" % esc(dog["file"]) if dog else "",
        "{{DOG_LINES}}": json.dumps(dog.get("lines", []) if dog else [], ensure_ascii=False),
        "{{OWNER}}": owner,
        "{{REPO}}": repo,
        "{{DOG_LABEL}}": esc(dog.get("label", "")) if dog else "",
        "{{DOG_EN}}": esc(dog.get("en", "")) if dog else "",
        "{{CLOCK}}": "" if static else now.strftime("%H:%M"),
        "{{COUNTDOWN}}": store.status_text(now),
        "{{SCHED}}": "[%d, %d, %d, %d]"
        % (
            store.SCHEDULE[0][0],
            store.SCHEDULE[0][1],
            store.SCHEDULE[1][0],
            store.SCHEDULE[1][1],
        ),
        "{{PAGE}}": "&nbsp;" if static else "%02d / %02d" % (today.month, today.day),
        "{{MONTH}}": "%d年%d月" % (today.year, today.month),
        "{{DAY}}": "%d" % today.day,
        "{{WEEK}}": "周%s" % WEEK[today.weekday()],
        "{{WEATHER}}": esc(weather.weather_text()),
        "{{CLOTHING}}": esc(weather.clothing_text()),
        "{{DATE}}": "%d月%d日 周%s" % (today.month, today.day, WEEK[today.weekday()]),
        "{{LINE}}": esc(store.current_line()),
        "{{TAB}}": tab,
        "{{TABS}}": render_tabs(tab, cnt),
        "{{PANES}}": render_panes(tab, cnt, page, static),
        "{{PROGRESS_TXT}}": "%d / %d 件" % (done_n, total),
        "{{PROGRESS_PCT}}": str(pct),
        "{{CALENDAR}}": render_calendar(today),
        "{{NEWS}}": render_news(),
        "{{QUOTE}}": esc(store.quote_of_day()),
        "{{REFRESH_META}}": "%d" % refresh_seconds,
        "{{FOOTER_L}}": "更新 %s ｜ 点狗狗会说话" % now.strftime("%H:%M"),
        "{{FOOTER_R}}": "每小时轮换 · %d 只" % len(dog_list),
    }

    out = (Path(__file__).resolve().parent / "template.html").read_text(encoding="utf-8")
    for k, v in tokens.items():
        out = out.replace(k, v)
    if static:
        # 贴图模式：日期不烙进 PNG，留给设备按服务器时间写
        out = re.sub(r'(<div class="day" id="dayline">).*?(</div>)', r'\1<b>&nbsp;</b>\2', out, count=1)
    return out


if __name__ == "__main__":
    print(render("todo")[:800])
