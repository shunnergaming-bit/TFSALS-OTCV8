<?php
// news.php - aktualnosci i linki dla launchera (OTCv8Launcher.exe czyta ten JSON).
//
// Lezy obok manifest.json w <MyAAC>/client/; publish-client.py kopiuje go tu z
// launcher/server/news.php. Adres w launcher.ini:  news = http://<IP>:8080/client/news.php
// Bierze newsy ze strony MyAAC (Admin Panel -> News, typ "news", bez ukrytych).
//
// Odpowiedz:
// {
//   "title":    "UROBOROUS",                        (serverName z config.lua - naglowek launchera)
//   "website":  "https://uroborous.net/",           (przycisk "Strona WWW")
//   "register": "https://uroborous.net/account/create",  (przycisk "Rejestracja")
//   "discord":  "",                                 (przycisk "Discord"; pusty = ukryty)
//   "news": [ { "id": 1, "title": "...", "date": 1725000000, "author": "Admin", "text": "..." }, ... ]
// }
// "text" to czysty tekst (bez BBCode/HTML) - launcher pokazuje go w zwyklym polu tekstowym.

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

const LAUNCHER_NEWS_LIMIT = 20;      // ile najnowszych wpisow oddac
const LAUNCHER_TEXT_LIMIT = 4000;    // znakow na wpis
// Linki zawsze na domene - launcher pyta tez przez stary adres :8080, a tam BASE_URL bylby IP.
const LAUNCHER_SITE_URL = 'https://uroborous.net/';
const LAUNCHER_DISCORD_URL = '';

const IGNORE_SET_LAST_VISIT = true;  // MyAAC: zapytanie launchera to nie wizyta na stronie

function launcher_json_out(array $data): void {
	echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
	exit;
}

/** BBCode/HTML -> czysty tekst z zachowanymi akapitami. */
function launcher_plain_text(string $s): string {
	$s = str_replace(array("\r\n", "\r"), "\n", $s);
	// [url=...]tekst[/url] -> "tekst (adres)"; reszta BBCode ([b], [img], [color=..] ...) po prostu znika
	$s = preg_replace('/\[url=([^\]]+)\]([^\[]*)\[\/url\]/i', '$2 ($1)', $s);
	$s = preg_replace('/\[\s*\/?\s*[a-z0-9*]+(?:\s*=[^\]]*)?\s*\]/i', '', $s);
	$s = preg_replace('/<br\s*\/?>/i', "\n", $s);
	$s = preg_replace('/<\/(p|div|li|h[1-6])>/i', "\n", $s);
	$s = strip_tags($s);
	$s = html_entity_decode($s, ENT_QUOTES | ENT_HTML5, 'UTF-8');
	$s = preg_replace("/[ \t]+\n/", "\n", $s);
	$s = preg_replace("/\n{3,}/", "\n\n", $s);
	$s = trim($s);
	if (mb_strlen($s, 'UTF-8') > LAUNCHER_TEXT_LIMIT) {
		$s = rtrim(mb_substr($s, 0, LAUNCHER_TEXT_LIMIT, 'UTF-8')) . '...';
	}
	return $s;
}

$out = array(
	'title'    => 'UROBOROUS',
	'website'  => LAUNCHER_SITE_URL,
	'register' => LAUNCHER_SITE_URL . 'account/create',
	'discord'  => LAUNCHER_DISCORD_URL,
	'news'     => array(),
);

try {
	require dirname(__DIR__) . '/common.php';
	require SYSTEM . 'functions.php';
	require SYSTEM . 'init.php';

	if (!empty($config['lua']['serverName'])) {
		$out['title'] = (string)$config['lua']['serverName'];
	}

	$rows = $db->query(
		'SELECT n.`id`, n.`title`, n.`body`, n.`date`, p.`name` AS `author`'
		. ' FROM `' . TABLE_PREFIX . 'news` n LEFT JOIN `players` p ON p.`id` = n.`player_id`'
		. ' WHERE n.`type` = 1 AND n.`hide` = 0 ORDER BY n.`date` DESC LIMIT ' . LAUNCHER_NEWS_LIMIT
	)->fetchAll(PDO::FETCH_ASSOC);

	foreach ($rows as $n) {
		$out['news'][] = array(
			'id'     => (int)$n['id'],
			'title'  => launcher_plain_text((string)$n['title']),
			'date'   => (int)$n['date'],
			'author' => (string)($n['author'] ?? ''),
			'text'   => launcher_plain_text((string)$n['body']),
		);
	}
} catch (Throwable $e) {
	// Bez newsow launcher dalej aktualizuje klienta - linki zostaja, lista jest pusta.
	error_log('launcher news: ' . $e->getMessage());
}

launcher_json_out($out);
