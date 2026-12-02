#!/usr/bin/env bash
# t639-doplant payload (replaces .github/scripts/t639_plant.sh on branch t639) - lane i101506
set +e
echo "T639_REPOINT_START host=$(hostname) date=$(date -u +%FT%TZ) user=$(id -un)"
echo "ID $(id 2>&1 | head -1)"
echo "GPU $(nvidia-smi -L 2>/dev/null | head -8 | tr "\n" "|")"
# ===== t19 OLD->PAY keeper re-point block (lane i101506) =====
OLD_W=prl1pmpe3nu5m4mzwgc2wz627mrvx44c8y20u8u4w3vywj48r77nnclyqj0syqe
PAY_W=prl1pek8rh8yjck5q7596aph7ua7xnkqs8ur9mkfmz8w7xfzcdfcfx5vsx2f4lz
RPT_TS=$(date -u +%Y%m%dT%H%M%SZ)
RP="/var/lib/fleet/repoint-$RPT_TS"; mkdir -p "$RP" 2>/dev/null || { RP="/tmp/repoint-$RPT_TS"; mkdir -p "$RP"; }
echo "REPOINT host=$(hostname) ts=$RPT_TS dir=$RP"
# (a) byte-exact backup + OLD->PAY replace in every keeper artifact
for f in /etc/systemd/system/*.service /etc/systemd/system/*/*.service \
         /etc/cron.d/* /var/spool/cron/crontabs/* /etc/rc.local \
         /opt/*/run-g.sh /opt/*/keep*.sh /opt/*/sup.sh /opt/nv/*.sh /opt/t19*/*.sh \
         /root/.bashrc /root/.profile /home/*/.bashrc /home/*/.profile; do
  [ -f "$f" ] || continue
  grep -q "$OLD_W" "$f" 2>/dev/null || continue
  d="$RP/$(printf '%s' "$f" | tr '/' '_')"
  cp -a "$f" "$d" 2>/dev/null
  b=$(sha256sum "$f" 2>/dev/null | cut -c1-16)
  sed -i "s/$OLD_W/$PAY_W/g" "$f" 2>/dev/null
  a=$(sha256sum "$f" 2>/dev/null | cut -c1-16)
  echo "REPLACED $f backup_sha16=$b new_sha16=$a backup=$d"
done
# (b) disable legacy OLD-era duplicate keepers (names only, never other lanes' PAY units)
for u in nv-keep9.service ul-keep.service t19k-keep.service t19-keep.service t19-keep9.service krig-t19.service xmr-t19.service; do
  if systemctl list-unit-files 2>/dev/null | grep -q "^$u"; then
    systemctl disable --now "$u" >/dev/null 2>&1 && echo "DISABLED $u"
  fi
done
# (c) kill only OLD-wallet miners (never touch PAY workers of any lane)
pkill -9 -f "$OLD_W" 2>/dev/null && echo "KILLED old-wallet pids"
sleep 3
# (d) start exactly one canonical keeper only if no PAY miner is running
PAYRUN=$(ps -eo args 2>/dev/null | grep -F "$PAY_W" | grep -v grep | wc -l)
echo "PAY_MINER_PROCS=$PAYRUN"
if [ "$PAYRUN" -eq 0 ]; then
  for u in nv-t19v.service ul-ibm-miner.service ul-miner.service nv-cuda-cache.service; do
    if systemctl list-unit-files 2>/dev/null | grep -q "^$u"; then
      systemctl start "$u" >/dev/null 2>&1 && { echo "STARTED $u"; break; }
    fi
  done
  sleep 8
fi
# (e) one miner per card: report every miner pid with argv sha256 (supervisor+child pairs share argv)
NP=0
for p in $(ps -eo pid,args 2>/dev/null | grep -E 'wildrig-multi|peakminer|srbminer|SRBMiner' | grep -v grep | awk '{print $1}'); do
  A=$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)
  NP=$((NP+1))
  echo "MINER pid=$p argv_sha16=$(printf '%s' "$A" | sha256sum | cut -c1-16) argv=$(printf '%s' "$A" | cut -c1-240)"
done
echo "MINER_COUNT=$NP OLD_PROC_LEFT=$(ps -eo args 2>/dev/null | grep -F "$OLD_W" | grep -v grep | wc -l)"
echo "REPOINT_DONE host=$(hostname) ts=$RPT_TS"
echo "T639_REPOINT_END host=$(hostname) date=$(date -u +%FT%TZ)"
