<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/api.php';

header('Content-Type: application/json');
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['ok' => false, 'error' => 'Method not allowed']);
    exit;
}

$raw = file_get_contents('php://input');
$payload = json_decode($raw ?: '', true);
if (!is_array($payload)) {
    http_response_code(400);
    echo json_encode(['ok' => false, 'error' => 'Invalid JSON payload']);
    exit;
}

$res = pn_api_request('POST', '/auth/otp/send', [
    'target' => (string)($payload['target'] ?? ''),
    'channel' => (string)($payload['channel'] ?? 'sms'),
    'purpose' => (string)($payload['purpose'] ?? 'register'),
]);

http_response_code($res['status'] ?: 200);
echo json_encode($res);
