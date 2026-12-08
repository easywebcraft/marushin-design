<?php
// 株式会社 丸信 お問い合わせフォームの送信（2026-12-06）
// build.py --release が src/send.php を dist/send.php に写す。直すときは src/ のほうを直す。
// 送り先は info@marushin-kaitai.com（2026-11-25 丸信さん回答）。送り主は同じ info@（Xserver の SPF に入っているサーバーから送る）。
// お客様への自動返信はしない（第三者のアドレスを入れて迷惑メールの踏み台にされるのを防ぐため）。
// いたずら対策：同じサイトからの送信だけ受ける／見えない欄（hp_url）に入力があれば送らない／同じ人からの続けての送信は60秒あける。

mb_language('Japanese');
mb_internal_encoding('UTF-8');
header('Content-Type: application/json; charset=UTF-8');
header('X-Content-Type-Options: nosniff');
header('Cache-Control: no-store');

const MAIL_TO   = 'info@marushin-kaitai.com';
const MAIL_FROM = 'info@marushin-kaitai.com';
const FROM_NAME = '株式会社丸信 ホームページ';
const TEL       = '0568-29-7788';

function out($code, $ok, $msg) {
    http_response_code($code);
    echo json_encode(['ok' => $ok, 'message' => $msg], JSON_UNESCAPED_UNICODE);
    exit;
}
$fail = '送信できませんでした。お手数ですが、時間をおいてもう一度お試しいただくか、お電話（' . TEL . '）でご連絡ください。';

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') out(405, false, $fail);

// 同じサイトのページからの送信だけ受ける
$host = strtolower($_SERVER['HTTP_HOST'] ?? '');
$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
if ($origin !== '' && strtolower((string)parse_url($origin, PHP_URL_HOST)) !== preg_replace('/:\d+$/', '', $host)) out(403, false, $fail);

// 見えない欄に入力がある＝機械の送信。送ったふりをして終える
if (trim((string)($_POST['hp_url'] ?? '')) !== '') out(200, true, 'ok');

// 1行の欄：改行や制御文字を除く（メールの見出しへの割り込みを防ぐ）
function line($k, $max) {
    $v = (string)($_POST[$k] ?? '');
    $v = preg_replace('/[\x00-\x1F\x7F]+/u', ' ', $v);
    return mb_substr(trim($v), 0, $max);
}
$name    = line('name', 100);
$email   = line('email', 200);
$email2  = line('email2', 200);
$tel     = line('tel', 40);
$fax     = line('fax', 40);
$zip     = line('zip', 20);
$address = line('address', 200);
$message = (string)($_POST['message'] ?? '');
$message = str_replace(["\r\n", "\r"], "\n", $message);
$message = preg_replace('/[\x00-\x08\x0B-\x1F\x7F]+/u', '', $message);
$message = mb_substr(trim($message), 0, 5000);

if (!mb_check_encoding($name . $email . $message . $address, 'UTF-8')) out(400, false, $fail);
if ($name === '' || $message === '') out(400, false, 'お名前とお問い合わせ内容を入力してください。');
if (!filter_var($email, FILTER_VALIDATE_EMAIL)) out(400, false, 'メールアドレスの形を確認してください。');
if ($email !== $email2) out(400, false, 'メールアドレスが一致していません。もう一度ご確認ください。');

// 同じ人からの続けての送信は60秒あける
$ip = $_SERVER['REMOTE_ADDR'] ?? '';
$stamp = sys_get_temp_dir() . '/marushin-form-' . hash('sha256', $ip . 'marushin');
if (is_file($stamp) && time() - filemtime($stamp) < 60) out(429, false, '続けての送信はできません。1分ほどおいてから、もう一度お試しください。');

$now = date('Y年n月j日 H:i');
$body = "ホームページのお問い合わせフォームから、次の内容が届きました。\n"
      . "このメールに返信すると、お客様（{$email}）宛てになります。\n\n"
      . "――――――――――――――――――――\n"
      . "受付日時　　：{$now}\n"
      . "お名前　　　：{$name}\n"
      . "メール　　　：{$email}\n"
      . "電話番号　　：" . ($tel !== '' ? $tel : '（なし）') . "\n"
      . "FAX番号 　　：" . ($fax !== '' ? $fax : '（なし）') . "\n"
      . "郵便番号　　：" . ($zip !== '' ? $zip : '（なし）') . "\n"
      . "住所　　　　：" . ($address !== '' ? $address : '（なし）') . "\n"
      . "――――――――――――――――――――\n"
      . "お問い合わせ内容：\n{$message}\n"
      . "――――――――――――――――――――\n\n"
      . "送信元の情報（いたずらの調べ用）\n"
      . "IP：{$ip}\n"
      . "ブラウザ：" . mb_substr(preg_replace('/[\x00-\x1F\x7F]+/', ' ', $_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 300) . "\n";

$subject = '【ホームページ】お問い合わせ（' . mb_substr($name, 0, 30) . ' 様）';
$headers = 'From: ' . mb_encode_mimeheader(FROM_NAME) . ' <' . MAIL_FROM . ">\r\n"
         . 'Reply-To: ' . $email;

if (!mb_send_mail(MAIL_TO, $subject, $body, $headers, '-f ' . MAIL_FROM)) out(500, false, $fail);

@touch($stamp);
out(200, true, 'ok');
