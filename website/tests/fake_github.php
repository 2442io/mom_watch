<?php
// Nachgebaute GitHub-API für website/tests/weiche.sh (Weiche › Von GitHub holen). Dateien liegen in GH_FILES/<build>/<name>.
// build-12 meldet absichtlich eine falsche Prüfsumme.
$dir = getenv('GH_FILES');
$base = 'http://' . $_SERVER['HTTP_HOST'];
$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$auth = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
header('Content-Type: application/json');
if ($auth !== 'Bearer github_pat_test_0123456789abcdefghij' && $auth !== 'Bearer github_pat_eigen_0123456789abcdefghij') { http_response_code(401); echo '{"message":"Bad credentials"}'; return; }

$rel = function (int $b) use ($dir, $base) {
    $assets = [];
    foreach (glob("$dir/$b/*") ?: [] as $i => $f) {
        $sha = $b === 12 ? str_repeat('0', 64) : hash_file('sha256', $f);
        $assets[] = ['id' => $b * 10 + $i, 'name' => basename($f), 'size' => filesize($f), 'digest' => "sha256:$sha", 'url' => "$base/dl/$b/" . basename($f)];
    }
    return ['tag_name' => "build-$b", 'name' => "Mom Watch 0.$b.0 (v$b)", 'draft' => false, 'published_at' => '2026-12-13T07:0' . ($b % 10) . ':00Z',
        'html_url' => "https://github.com/o/r/releases/tag/build-$b", 'body' => "Im Changelog erwähnt: Weiche 1.0.0\n\n- `momwatch-weiche.zip`: Weiche " . trim((string)@file_get_contents("$dir/$b.weiche")) . "; ab 1.6.0 …", 'assets' => $assets];
};
$builds = array_map('intval', array_map('basename', glob("$dir/[0-9]*", GLOB_ONLYDIR) ?: []));
rsort($builds);

if (preg_match('#^/repos/[^/]+/[^/]+$#', $path)) { echo '{"full_name":"o/r"}'; return; }
if (preg_match('#^/repos/[^/]+/[^/]+/releases$#', $path)) { echo json_encode(array_map($rel, $builds)); return; }
if (preg_match('#^/repos/[^/]+/[^/]+/releases/tags/build-(\d+)$#', $path, $m) && in_array((int)$m[1], $builds, true)) { echo json_encode($rel((int)$m[1])); return; }
if (preg_match('#^/dl/(\d+)/([A-Za-z0-9._-]+)$#', $path, $m) && is_file("$dir/$m[1]/$m[2]")) {
    if (($_SERVER['HTTP_ACCEPT'] ?? '') !== 'application/octet-stream') { http_response_code(415); return; }
    header('Content-Type: application/octet-stream');
    readfile("$dir/$m[1]/$m[2]");
    return;
}
http_response_code(404);
echo '{"message":"Not Found"}';
