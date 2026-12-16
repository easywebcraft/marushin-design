#!/bin/bash
# 丸信（marushin-kaitai.com）の新サイトを Xserver へ置く（2026-12-06。lfgroup-design/deploy.sh と同じ作り）。
#   ./deploy.sh          ... 何が変わるかを表示するだけ（置かない）
#   ./deploy.sh --go     ... Xserver の public_html へ置く（置く前に、サーバー側へバックアップを残す）
#
# 置き場所は LF さんの Xserver アカウント（sv16671・~/.ssh/config の別名 lfgroup-xserver）の marushin-kaitai.com/public_html。
# ネームサーバーがヘテムルのうちは、置いても外の人には見えない（今のサイトはヘテムルが出している）。
# 確かめ方：Xserver の「動作確認URL」、または
#   curl --resolve www.marushin-kaitai.com:80:$(dig +short sv16671.xserver.jp) http://www.marushin-kaitai.com/
# - 内容（チェックサム）が変わったファイルだけを送る。--delete は付けない（Xserver の認証ファイルなどを消さないため）
# - 反映は git（origin/main）と同じ内容のときだけ
set -euo pipefail
cd "$(dirname "$0")"

TARGET="${MS_SSH_TARGET:-lfgroup-xserver}"
REMOTE_ROOT="marushin-kaitai.com"
REMOTE_DIR="${REMOTE_ROOT}/public_html/"
SITE_URL="https://www.marushin-kaitai.com"   # www あり／なしは未決定（決まったらここと .htaccess を直す）
SSH_CMD="ssh -o BatchMode=yes"

GIT_SHA="$(git rev-parse --short HEAD)"
GIT_MSG="$(git log -1 --format=%s)"
if [ "${1:-}" = "--go" ]; then
  git fetch -q origin
  DIRTY="$(git status --porcelain)"
  if [ -n "${DIRTY}" ]; then echo "未コミットの変更があるので止めます（先にコミットして push してください）"; echo "${DIRTY}" | head; exit 1; fi
  if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then echo "今のコミット（${GIT_SHA}）が origin/main と違うので止めます（push または pull してください）"; exit 1; fi
fi

echo "== 公開用の書き出し（${SITE_URL}）  git: ${GIT_SHA} ${GIT_MSG}"
python3 build.py --release --site-url "${SITE_URL}" --force | sed -n '/確かめること/,$p' || true
for f in index.html .htaccess send.php favicon.ico sitemap.xml robots.txt; do test -f "dist/$f" || { echo "dist/$f がありません"; exit 1; }; done
if grep -rl "公開する日を入れます\|確認用のページでは送信されません" dist --include="*.html" >/dev/null 2>&1; then
  echo "確認用の文言が残っているので止めます"; exit 1
fi

if [ "${1:-}" = "--go" ]; then
  STAMP="$(date +%Y%m%d-%H%M%S)"
  echo "== サーバー側にバックアップ：${REMOTE_ROOT}/_backup_${STAMP}"
  ${SSH_CMD} "${TARGET}" "cp -a ${REMOTE_ROOT}/public_html ${REMOTE_ROOT}/_backup_${STAMP} && ls -dt ${REMOTE_ROOT}/_backup_* | tail -n +6 | xargs -r rm -rf"
  echo "== Xserver へ置きます（${TARGET}:${REMOTE_DIR}）"
  rsync -rlzc --itemize-changes -e "${SSH_CMD}" dist/ "${TARGET}:${REMOTE_DIR}" | grep -c "^<" | sed 's/^/   送ったファイル：/'
  echo "$(date '+%F %T') ${GIT_SHA} ${GIT_MSG}" | ${SSH_CMD} "${TARGET}" "cat >> ${REMOTE_ROOT}/_deploy_log.txt"
  echo "== 置きました。戻す：  ssh ${TARGET} \"rsync -a ${REMOTE_ROOT}/_backup_${STAMP}/ ${REMOTE_DIR}\""
else
  echo "== 確認のみ（置きません）。変わるファイルの数："
  rsync -rlnzc --itemize-changes -e "${SSH_CMD}" dist/ "${TARGET}:${REMOTE_DIR}" | grep -c "^<" || true
  echo "== サーバーだけにあるファイル（消しません）："
  rsync -rlnc --delete --itemize-changes -e "${SSH_CMD}" dist/ "${TARGET}:${REMOTE_DIR}" | grep -E "^\*deleting" | sed 's/^\*deleting /   /' || true
  echo "== 問題なければ  ./deploy.sh --go"
fi
