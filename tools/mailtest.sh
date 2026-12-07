#!/bin/bash
# 丸信の新しいメール（Xserver）に、受信テストのメールを送る（2026-12-07）。
#   ./tools/mailtest.sh                 ... 7アドレスすべてに1通ずつ送る
#   ./tools/mailtest.sh jimu soumu      ... 指定したアドレスだけに送る（@より前だけ書く）
#   ./tools/mailtest.sh --check         ... 送らずに、各受信箱に何通残っているかを見る（PCが「サーバーに残す」設定だと受け取っても減らないので、目安にとどめる）
#   ./tools/mailtest.sh --clean         ... 受信箱に残っている受信テストのメールだけを消す
#
# Xserver（LF さんのアカウント・~/.ssh/config の lfgroup-xserver）の中から送るので、
# ネームサーバーを変える前でも、Xserver の受信箱に直接入る。パスワードは使わない。
set -euo pipefail
ALL=(info jimu kushima koujibu soumu contact eigyo)
T=lfgroup-xserver
B=marushin-kaitai.com/mail/marushin-kaitai.com

if [ "${1:-}" = "--check" ]; then
  for a in "${ALL[@]}"; do
    n=$(ssh -o BatchMode=yes $T "ls $B/$a@marushin-kaitai.com/new $B/$a@marushin-kaitai.com/cur 2>/dev/null | grep -c '^[0-9]' || true")
    echo "  $a@ : サーバーに残っているメール ${n} 通"
  done
  exit 0
fi
if [ "${1:-}" = "--clean" ]; then
  ssh -o BatchMode=yes $T "grep -l '^X-EWC-Test: yes' $B/*/new/* $B/*/cur/* 2>/dev/null | xargs -r rm -v | wc -l | sed 's/^/  消したテストメール：/'"
  exit 0
fi

TO=("$@"); [ ${#TO[@]} -eq 0 ] && TO=("${ALL[@]}")
NOW=$(date '+%H:%M')
for a in "${TO[@]}"; do
  subj=$(printf 'EWCの受信テスト（消します） %s %s' "$a" "$NOW" | base64)
  body="株式会社丸信 ${a}@marushin-kaitai.com の受信テストです（EWC・${NOW}）。
このメールが届いていれば、新しいメールサーバーで受け取れています。確認後は消してください。"
  printf 'Subject: =?UTF-8?B?%s?=\nFrom: EWC <info@marushin-kaitai.com>\nTo: %s@marushin-kaitai.com\nX-EWC-Test: yes\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nContent-Transfer-Encoding: 8bit\n\n%s\n' "$subj" "$a" "$body" \
    | ssh -o BatchMode=yes $T "/usr/sbin/sendmail -f info@marushin-kaitai.com $a@marushin-kaitai.com"
  echo "  送りました → $a@marushin-kaitai.com"
done
echo "（各PCで「受信」を押して確かめてください。残りは  ./tools/mailtest.sh --check  で見られます）"
