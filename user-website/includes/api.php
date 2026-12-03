<?php
declare(strict_types=1);

require_once __DIR__ . '/config.php';

/**
 * Calls the Property Network REST API via cURL.
 *
 * @return array{ok:bool, status:int, data:mixed, error:?string, raw:array}
 */
function pn_api_request(string $method, string $path, ?array $body = null, ?string $token = null, ?array $multipart = null): array
{
    $url = rtrim(PN_API_BASE, '/') . '/' . ltrim($path, '/');
    $ch = curl_init($url);
    if ($ch === false) {
        return [
            'ok' => false,
            'status' => 503,
            'data' => null,
            'error' => 'Failed to initialize HTTP client',
            'raw' => [],
        ];
    }

    $headers = ['Accept: application/json'];
    $authToken = $token ?? ($_SESSION['pn_token'] ?? null);
    if (!empty($authToken)) {
        $headers[] = 'Authorization: Bearer ' . $authToken;
    }

    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 15);
    curl_setopt($ch, CURLOPT_CUSTOMREQUEST, strtoupper($method));

    if ($multipart !== null) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, $multipart);
    } elseif ($body !== null) {
        $headers[] = 'Content-Type: application/json';
        curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($body));
    }

    curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);
    $rawBody = curl_exec($ch);
    $curlErr = curl_error($ch);
    $status = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
    // CurlHandle closes automatically when released in PHP 8.0+; unset avoids PHP 8.5 deprecation
    unset($ch);

    if ($rawBody === false || $curlErr !== '') {
        return [
            'ok' => false,
            'status' => 503,
            'data' => null,
            'error' => 'Backend service unreachable: ' . $curlErr,
            'raw' => [],
        ];
    }

    $decoded = json_decode($rawBody, true);
    if (!is_array($decoded)) {
        return [
            'ok' => false,
            'status' => $status ?: 500,
            'data' => null,
            'error' => 'Unexpected non-JSON response from API',
            'raw' => [],
        ];
    }

    $ok = $status >= 200 && $status < 400 && ($decoded['success'] ?? true) !== false;
    $errMsg = null;
    if (!$ok) {
        $errMsg = $decoded['error']['message'] ?? ('Request failed with HTTP ' . $status);
    }

    return [
        'ok' => $ok,
        'status' => $status,
        'data' => $decoded['data'] ?? null,
        'error' => $errMsg,
        'raw' => $decoded,
    ];
}
