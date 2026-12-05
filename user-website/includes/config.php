<?php
declare(strict_types=1);

if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    session_start();
}

define('PN_API_BASE', $_SERVER['PN_API_BASE'] ?? (getenv('PN_API_BASE') ?: 'http://127.0.0.1:4000/api/v1'));
define('PN_ADMIN_URL', $_SERVER['PN_ADMIN_URL'] ?? (getenv('PN_ADMIN_URL') ?: 'http://127.0.0.1:4000/admin'));

function e(?string $value): string
{
    return htmlspecialchars((string)($value ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

function format_inr(mixed $amount): string
{
    $num = (float)($amount ?? 0);
    if ($num >= 10000000) {
        return '₹' . number_format($num / 10000000, 2) . ' Cr';
    }
    if ($num >= 100000) {
        return '₹' . number_format($num / 100000, 2) . ' L';
    }
    return '₹' . number_format($num, 0);
}

function pn_csrf_token(): string
{
    if (empty($_SESSION['pn_csrf'])) {
        $_SESSION['pn_csrf'] = bin2hex(random_bytes(24));
    }
    return $_SESSION['pn_csrf'];
}

function pn_verify_csrf(?string $token): bool
{
    return !empty($_SESSION['pn_csrf']) && is_string($token) && hash_equals($_SESSION['pn_csrf'], $token);
}

function pn_is_logged_in(): bool
{
    return !empty($_SESSION['pn_token']) && !empty($_SESSION['pn_user']);
}

function pn_current_user(): ?array
{
    return $_SESSION['pn_user'] ?? null;
}

function pn_flash(string $type, string $message): void
{
    $_SESSION['pn_flashes'][] = ['type' => $type, 'message' => $message];
}

function pn_consume_flashes(): array
{
    $flashes = $_SESSION['pn_flashes'] ?? [];
    unset($_SESSION['pn_flashes']);
    return $flashes;
}

function category_label(string $cat): string
{
    return match ($cat) {
        'residential_plot' => 'Residential Plot',
        'flat_apartment' => 'Flat / Apartment',
        'independent_house' => 'Independent House',
        'commercial' => 'Commercial Property',
        default => ucwords(str_replace('_', ' ', $cat)),
    };
}
