<?php
declare(strict_types=1);
require_once __DIR__ . '/api.php';

$pageTitle = $pageTitle ?? 'Property Network | Verified Real Estate Marketplace';
$activePage = $activePage ?? 'home';
$user = pn_current_user();
$flashes = pn_consume_flashes();
?>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title><?= e($pageTitle) ?></title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=Playfair+Display:wght@600;700&display=swap" rel="stylesheet">
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
  <link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.min.css" rel="stylesheet">
  <link rel="stylesheet" href="/assets/css/style.css">
</head>
<body>
  <a href="#main-content" class="skip-link visually-hidden-focusable">Skip to main content</a>
  <div class="pn-scroll-progress" aria-hidden="true"></div>

  <header class="pn-header sticky-top">
    <nav class="navbar navbar-expand-lg navbar-dark py-2" aria-label="Primary">
      <div class="container">
        <a class="navbar-brand d-flex align-items-center gap-2 fw-bold" href="/index.php">
          <span class="pn-crest" aria-hidden="true">PN</span>
          <span>PROPERTY NETWORK</span>
        </a>

        <button
          class="navbar-toggler"
          type="button"
          data-bs-toggle="collapse"
          data-bs-target="#pnNavbar"
          aria-controls="pnNavbar"
          aria-expanded="false"
          aria-label="Toggle navigation menu"
        >
          <span class="navbar-toggler-icon"></span>
        </button>

        <div class="collapse navbar-collapse" id="pnNavbar">
          <ul class="navbar-nav me-auto mb-2 mb-lg-0 ms-lg-3 gap-lg-1">
            <li class="nav-item">
              <a class="nav-link <?= $activePage === 'home' ? 'active' : '' ?>" href="/index.php" <?= $activePage === 'home' ? 'aria-current="page"' : '' ?>>Introduction</a>
            </li>
            <li class="nav-item">
              <a class="nav-link <?= $activePage === 'properties' ? 'active' : '' ?>" href="/properties.php" <?= $activePage === 'properties' ? 'aria-current="page"' : '' ?>>Browse Properties</a>
            </li>
            <li class="nav-item">
              <a class="nav-link <?= $activePage === 'compare' ? 'active' : '' ?>" href="/compare.php" <?= $activePage === 'compare' ? 'aria-current="page"' : '' ?>>Compare</a>
            </li>
            <li class="nav-item">
              <a class="nav-link" href="/index.php#how-it-works">How It Works</a>
            </li>
            <li class="nav-item">
              <a class="nav-link" href="/index.php#privacy-guarantee">Privacy &amp; Trust</a>
            </li>
          </ul>

          <div class="d-flex align-items-center gap-2 flex-wrap">
            <?php if (pn_is_logged_in()): ?>
              <a href="/dashboard.php?tab=wishlist" class="btn btn-outline-light btn-sm">
                <i class="bi bi-heart me-1" aria-hidden="true"></i>Wishlist
              </a>
              <a href="/dashboard.php" class="btn btn-gold btn-sm fw-semibold">
                <i class="bi bi-person-circle me-1" aria-hidden="true"></i><?= e($user['fullName'] ?? 'My Account') ?>
              </a>
              <form action="/auth.php?action=logout" method="POST" class="d-inline">
                <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
                <button type="submit" class="btn btn-outline-warning btn-sm">Logout</button>
              </form>
            <?php else: ?>
              <a href="/auth.php?mode=login" class="btn btn-outline-light btn-sm">Buyer Sign In</a>
              <a href="/auth.php?mode=register" class="btn btn-gold btn-sm fw-semibold">Register Free</a>
            <?php endif; ?>
          </div>
        </div>
      </div>
    </nav>
  </header>

  <main id="main-content" tabindex="-1">
    <?php if (!empty($flashes)): ?>
      <div class="container pt-3" aria-live="polite">
        <?php foreach ($flashes as $f): ?>
          <div class="alert alert-<?= e($f['type']) ?> alert-dismissible fade show shadow-sm" role="alert">
            <?= e($f['message']) ?>
            <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Close alert"></button>
          </div>
        <?php endforeach; ?>
      </div>
    <?php endif; ?>
