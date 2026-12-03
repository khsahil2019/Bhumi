<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/header.php';

$pageTitle = 'Compare Properties | Property Network';
$activePage = 'compare';

$rawIds = trim((string)($_GET['ids'] ?? ''));
$compareList = [];
if ($rawIds !== '') {
    $res = pn_api_request('GET', '/properties/compare?ids=' . urlencode($rawIds));
    if ($res['ok'] && is_array($res['data'])) {
        $compareList = $res['data'];
    }
} else {
    // Load up to 3 active properties as a quick comparison starter
    $res = pn_api_request('GET', '/properties/public?limit=3');
    if ($res['ok'] && is_array($res['data'])) {
        $compareList = $res['data'];
    }
}
?>

<div class="container py-4">
  <div class="d-flex flex-wrap justify-content-between align-items-center mb-4 gap-2">
    <div>
      <h1 class="h2 font-display fw-bold text-navy mb-1">Compare Shortlisted Properties</h1>
      <p class="text-muted small mb-0">Side-by-side comparison of verified public specifications.</p>
    </div>
    <a href="/properties.php" class="btn btn-navy btn-sm">Browse More Properties</a>
  </div>

  <?php if (empty($compareList)): ?>
    <div class="alert alert-info">Select at least two properties from your wishlist or catalog to compare.</div>
  <?php else: ?>
    <div class="card border-0 shadow-sm">
      <div class="table-responsive" tabindex="0" role="region" aria-labelledby="cmp-cap">
        <table class="table table-bordered align-middle mb-0">
          <caption id="cmp-cap" class="visually-hidden">Side-by-side property comparison</caption>
          <thead class="table-light">
            <tr>
              <th scope="col" style="min-width: 170px;">Attribute</th>
              <?php foreach ($compareList as $p): ?>
                <th scope="col" style="min-width: 220px;">
                  <a href="/property.php?id=<?= urlencode((string)$p['id']) ?>" class="text-navy text-decoration-none">
                    <?= e($p['property_code']) ?>: <?= e($p['title']) ?>
                  </a>
                </th>
              <?php endforeach; ?>
            </tr>
          </thead>
          <tbody>
            <tr>
              <th scope="row">Asking Price</th>
              <?php foreach ($compareList as $p): ?>
                <td class="fw-bold text-navy"><?= e(format_inr($p['asking_price'])) ?></td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Category</th>
              <?php foreach ($compareList as $p): ?>
                <td><?= e(category_label((string)$p['category'])) ?></td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Location</th>
              <?php foreach ($compareList as $p): ?>
                <td><?= e($p['locality'] . ', ' . $p['city'] . ', ' . $p['state']) ?></td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Plot / Built-up Area</th>
              <?php foreach ($compareList as $p): ?>
                <td>
                  <?= !empty($p['plot_size_sqft']) ? e(number_format((float)$p['plot_size_sqft']) . ' sq.ft plot') : '-' ?>
                  <?= !empty($p['built_up_area_sqft']) ? '<br>' . e(number_format((float)$p['built_up_area_sqft']) . ' sq.ft built-up') : '' ?>
                </td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Facing Direction</th>
              <?php foreach ($compareList as $p): ?>
                <td><?= e($p['facing_direction'] ?? '-') ?></td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Road Width</th>
              <?php foreach ($compareList as $p): ?>
                <td><?= !empty($p['road_width_ft']) ? e((string)$p['road_width_ft'] . ' ft') : '-' ?></td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Status</th>
              <?php foreach ($compareList as $p): ?>
                <td><?= e(ucwords(str_replace('_', ' ', (string)$p['construction_status']))) ?></td>
              <?php endforeach; ?>
            </tr>
            <tr>
              <th scope="row">Negotiable</th>
              <?php foreach ($compareList as $p): ?>
                <td><?= !empty($p['is_negotiable']) ? 'Yes' : 'Fixed Price' ?></td>
              <?php endforeach; ?>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  <?php endif; ?>
</div>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
