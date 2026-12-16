#!/bin/sh
# DontUseFBInk
# 狗狗打工屋 · 全屏模式
#
# 要点：
# 1) 不停 framework（保留触屏/书库），靠重绘占屏
# 2) 启动后等 8 秒再首刷——让书库关闭动画的重绘先结束，否则刚贴上就被盖
# 3) 时间取自服务器 HTTP Date 头（设备时钟不准也能显示正确时间）
# 4) 每分钟只重写时间（局部刷），每 INTERVAL 秒重拉整图（整帧刷）

SERVER="https://zzjz-zn.github.io"
DIR="/mnt/us/documents/.dogdash"
IMG="$DIR/dash.png"
PID="$DIR/full.pid"
LOG="$DIR/full.log"
FBINK="/mnt/us/libkh/bin/fbink"
FDIR="/usr/java/lib/fonts"
CLOCK_FONT="$FDIR/Bookerly-Bold.ttf"
[ -f "$CLOCK_FONT" ] || CLOCK_FONT="$FDIR/Amazon-Ember-Bold.ttf"
INTERVAL=120
SELF="/mnt/us/documents/狗狗看板-全屏模式.sh"

log() { echo "[$(date +%H:%M:%S)] $*" >> "$LOG" 2>/dev/null; }

kill_all() {
    if [ -f "$PID" ]; then
        kill "$(cat "$PID")" 2>/dev/null
        rm -f "$PID"
    fi
    for p in $(ps -ef 2>/dev/null | grep "狗狗看板-全屏模式" | grep -v grep | awk '{print $2}'); do
        [ "$p" = "$$" ] && continue
        kill "$p" 2>/dev/null
    done
}

# 从服务器 Date 头算北京时间，输出 "HH:MM 周几(0=周日)"
server_time() {
    hdr=$(curl -sI --max-time 8 "$SERVER/" 2>/dev/null | grep -i "^date:" | head -1 | sed 's/^[Dd]ate:[ ]*//' | tr -d '\r')
    log "hdr=[$hdr]"
    if [ -n "$hdr" ]; then
        echo "$hdr" | awk '
        function civil(y, m, d,   era, yoe, doy, doe) {
            y -= (m <= 2);
            era = int(y/400);
            yoe = y - era*400;
            doy = int((153*(m + (m > 2 ? -3 : 9)) + 2)/5) + d - 1;
            doe = yoe*365 + int(yoe/4) - int(yoe/100) + doy;
            return era*146097 + doe - 719468;
        }
        {
            split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", mm, " ");
            for (i = 1; i <= 12; i++) mon[mm[i]] = i;
            days = civil($4 + 0, mon[$3], $2 + 0);
            split($5, t, ":");
            epoch = days * 86400 + t[1]*3600 + t[2]*60 + t[3];
            local = epoch + 8*3600;
            sec = local % 86400;
            wd = (days + 4) % 7;
            # 月/日
            z = days + 719468;
            era = int(z / 146097);
            doe = z - era * 146097;
            yoe = int((doe - int(doe/1460) + int(doe/36524) - int(doe/146096)) / 365);
            yy = yoe + era * 400;
            doy = doe - (365*yoe + int(yoe/4) - int(yoe/100));
            mp = int((5*doy + 2)/153);
            dd = doy - int((153*mp + 2)/5) + 1;
            mm2 = mp + (mp < 10 ? 3 : -9);
            yy += (mm2 <= 2);
            months = mm2; days2 = dd;
            printf "%02d:%02d %d %d %d", int(sec/3600), int((sec%3600)/60), wd, months, days2;
        }'
    else
        # 取不到服务器时间就退回设备时间
        mm=$(date +%m); dd=$(date +%d); mm=${mm#0}; dd=${dd#0}
        printf "%s %d %d %d" "$(date +%H:%M)" $(( $(date +%u) % 7 )) "$mm" "$dd"
    fi
}

gap() {
    g=$1
    if [ "$g" -le 0 ]; then echo "0 分"; return; fi
    hh=$((g / 60)); mm=$((g % 60))
    if [ "$hh" -gt 0 ] && [ "$mm" -gt 0 ]; then echo "$hh 小时 $mm 分"
    elif [ "$hh" -gt 0 ]; then echo "$hh 小时"
    else echo "$mm 分"; fi
}

status_text() {
    hh=${1%%:*}; mi=${1##*:}; wd=$2
    hh=${hh#0}; mi=${mi#0}; [ -z "$hh" ] && hh=0; [ -z "$mi" ] && mi=0
    m=$((hh * 60 + mi))
    if [ "$wd" -eq 0 ] || [ "$wd" -eq 6 ]; then echo "周末 · 不用上班"; return; fi
    if [ "$m" -lt 510 ]; then echo "距上班 $(gap $((510 - m)))"
    elif [ "$m" -lt 690 ]; then echo "上午 · 距下班 $(gap $((690 - m)))"
    elif [ "$m" -lt 840 ]; then echo "午休 · 距上班 $(gap $((840 - m)))"
    elif [ "$m" -lt 1050 ]; then echo "下午 · 距下班 $(gap $((1050 - m)))"
    elif [ "$m" -eq 1050 ]; then echo "刚下班"
    else echo "已下班 $(gap $((m - 1050)))"; fi
}

fetch() {
    curl -s --max-time 25 "$SERVER/dash.png?t=$(date +%s)" -o "$IMG.part" 2>/dev/null
    if [ -s "$IMG.part" ]; then mv "$IMG.part" "$IMG"; fi
    rm -f "$IMG.part"
    [ -s "$IMG" ]
}

paint() {
    [ -s "$IMG" ] || return 1
    if [ -x "$FBINK" ]; then
        "$FBINK" -q -f -g "file=$IMG"
    elif command -v eips >/dev/null 2>&1; then
        eips -f -g "$IMG"
    else
        return 1
    fi
}

stamp() {
    [ -x "$FBINK" ] || return 0
    info=$(server_time)
    set -- $info
    now=$1; wd=$2; mon=$3; day=$4
    log "time: $info"
    WEEKS="周日 周一 周二 周三 周四 周五 周六"
    week=$(echo $WEEKS | cut -d' ' -f$((wd + 1)))
    date_text="2026年${mon}月 · ${day} ${week}"
    date_short=$(printf "%02d / %02d" "$mon" "$day")
    "$FBINK" -q -t "regular=$CLOCK_FONT,px=150,top=86,left=560" "$now" 2>/dev/null
    # 状态行：自动探测设备上的中文字体，有就用 fbink 盖掉构建时烙的那行（白底覆盖）
    cjk=""
    for f in STHeitiMedium.ttf STHeitiBold.ttf STSongMedium.ttf STSongBold.ttf STHeitiTC.ttf STSongTC.ttf CJK.ttf Hei.ttf DroidSansFallback.ttf; do
        [ -f "$FDIR/$f" ] && { cjk="$FDIR/$f"; break; }
    done
    if [ -z "$cjk" ] && [ -d "$FDIR" ]; then
        cjk=$(ls "$FDIR" 2>/dev/null | grep -iE "stheit|stsong|cjk|hei|song" | head -1)
        [ -n "$cjk" ] && cjk="$FDIR/$cjk"
    fi
    log "cjk=$cjk"
    [ -n "$cjk" ] && "$FBINK" -q -t "regular=$cjk,px=22,top=236,left=576" "$(status_text "$now" "$wd")" 2>/dev/null
    [ -n "$cjk" ] && "$FBINK" -q -t "regular=$cjk,px=24,top=278,left=576" "$date_text" 2>/dev/null
    [ -n "$cjk" ] && "$FBINK" -q -t "regular=$cjk,px=20,top=10,left=946" "$date_short" 2>/dev/null
    return 0
}

if [ "$FULL_LOOP" = "1" ]; then
    mkdir -p "$DIR"
    log "worker start pid=$$"
    echo $$ > "$PID"
    lipc-set-prop com.lab126.powerd preventScreenSaver 1 >/dev/null 2>&1

    # 等书库关闭动画的重绘结束，否则第一张马上被盖
    sleep 8

    if fetch; then log "fetch ok"; else log "fetch FAIL"; fi
    if paint; then log "paint ok"; else log "paint FAIL"; fi
    stamp
    log "first paint done"

    tick=0
    while [ -f "$PID" ]; do
        sleep 60
        tick=$((tick + 1))
        if [ $((tick % 2)) -eq 0 ]; then
            # 每 2 分钟重拉整图（整帧刷）
            if fetch; then
                log "refetch ok"
                paint
            else
                log "refetch FAIL"
            fi
        fi
        # 每分钟只覆盖时间（局部刷，不黑闪）
        stamp
    done

    lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1
    exit 0
fi

mkdir -p "$DIR"
log "=== launcher start ==="
kill_all
log "kill_all done"
sleep 1
FULL_LOOP=1 nohup sh "$SELF" >>"$LOG" 2>&1 &
log "spawned worker"
sleep 1
echo "已启动：8 秒后首刷，之后每分钟更新时间、每 2 分钟换整图"
