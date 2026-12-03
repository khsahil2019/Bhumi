<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/header.php';
require_once __DIR__ . '/includes/property_card.php';

$pageTitle = 'Browse & Filter Properties | Property Network';
$activePage = 'properties';

$filters = [
    'q' => trim((string)($_GET['q'] ?? '')),
    'state' => trim((string)($_GET['state'] ?? '')),
    'city' => trim((string)($_GET['city'] ?? '')),
    'locality' => trim((string)($_GET['locality'] ?? '')),
    'areaName' => trim((string)($_GET['areaName'] ?? '')),
    'pinCode' => trim((string)($_GET['pinCode'] ?? '')),
    'category' => trim((string)($_GET['category'] ?? '')),
    'minBudget' => trim((string)($_GET['minBudget'] ?? '')),
    'maxBudget' => trim((string)($_GET['maxBudget'] ?? '')),
    'minPlotSize' => trim((string)($_GET['minPlotSize'] ?? '')),
    'minBuiltUpArea' => trim((string)($_GET['minBuiltUpArea'] ?? '')),
    'facingDirection' => trim((string)($_GET['facingDirection'] ?? '')),
    'constructionStatus' => trim((string)($_GET['constructionStatus'] ?? '')),
    'isNegotiable' => trim((string)($_GET['isNegotiable'] ?? '')),
    'sort' => trim((string)($_GET['sort'] ?? 'featured')),
    'page' => max(1, (int)($_GET['page'] ?? 1)),
];

$queryArr = array_filter($filters, fn($v) => $v !== '' && $v !== null);
$res = pn_api_request('GET', '/properties/public?' . http_build_query($queryArr));
$properties = $res['ok'] && is_array($res['data']) ? $res['data'] : [];
?>

<div class="container py-4">
  <div class="d-flex flex-wrap justify-content-between align-items-center mb-3 gap-2">
    <div>
      <h1 class="h2 font-display fw-bold text-navy mb-1">Verified Property Search</h1>
      <p class="text-muted small mb-0">Filter by location, budget, plot dimensions, facing direction, and readiness.</p>
    </div>
    <a href="/compare.php" class="btn btn-outline-secondary btn-sm">
      <i class="bi bi-columns-gap me-1" aria-hidden="true"></i>Compare Properties
    </a>
  </div>

  <!-- Quick 1-Click Exploration Chips -->
  <div class="d-flex flex-wrap gap-2 mb-4" aria-label="Quick property category filters">
    <a href="/properties.php" class="pn-chip-link <?= empty($filters['category']) && empty($filters['isNegotiable']) && empty($filters['constructionStatus']) ? 'active' : '' ?>">All Verified</a>
    <a href="/properties.php?sort=featured" class="pn-chip-link <?= $filters['sort'] === 'featured' && empty($filters['category']) ? 'active' : '' ?>"><i class="bi bi-star-fill text-gold" aria-hidden="true"></i>Featured</a>
    <a href="/properties.php?category=residential_plot" class="pn-chip-link <?= $filters['category'] === 'residential_plot' ? 'active' : '' ?>">Residential Plots</a>
    <a href="/properties.php?category=flat_apartment" class="pn-chip-link <?= $filters['category'] === 'flat_apartment' ? 'active' : '' ?>">Flats &amp; Apartments</a>
    <a href="/properties.php?category=independent_house" class="pn-chip-link <?= $filters['category'] === 'independent_house' ? 'active' : '' ?>">Independent Houses</a>
    <a href="/properties.php?category=commercial" class="pn-chip-link <?= $filters['category'] === 'commercial' ? 'active' : '' ?>">Commercial</a>
    <a href="/properties.php?isNegotiable=true" class="pn-chip-link <?= $filters['isNegotiable'] === 'true' ? 'active' : '' ?>">Negotiable</a>
    <a href="/properties.php?constructionStatus=ready_to_move" class="pn-chip-link <?= $filters['constructionStatus'] === 'ready_to_move' ? 'active' : '' ?>">Ready to Move</a>
  </div>

  <div class="row g-4">
    <!-- Filter Sidebar -->
    <aside class="col-lg-3">
      <div class="card border-0 shadow-sm">
        <div class="card-header bg-navy text-white fw-semibold">
          <i class="bi bi-sliders me-2 text-gold" aria-hidden="true"></i>Search Filters
        </div>
        <div class="card-body">
          <search>
            <form action="/properties.php" method="GET" class="d-grid gap-3">
              <div>
                <label for="f-q" class="form-label small fw-semibold">Keyword / ID</label>
                <input type="search" id="f-q" name="q" class="form-control form-control-sm" value="<?= e($filters['q']) ?>" placeholder="Title, code, area...">
              </div>

              <div class="row g-2">
                <div class="col-6">
                  <label for="f-state" class="form-label small fw-semibold">State</label>
                  <input type="text" id="f-state" name="state" class="form-control form-control-sm" value="<?= e($filters['state']) ?>" placeholder="Karnataka">
                </div>
                <div class="col-6">
                  <label for="f-city" class="form-label small fw-semibold">City</label>
                  <input type="text" id="f-city" name="city" class="form-control form-control-sm" value="<?= e($filters['city']) ?>" placeholder="Bengaluru">
                </div>
              </div>

              <div class="row g-2">
                <div class="col-7">
                  <label for="f-locality" class="form-label small fw-semibold">Locality</label>
                  <input type="text" id="f-locality" name="locality" class="form-control form-control-sm" value="<?= e($filters['locality']) ?>" placeholder="Whitefield">
                </div>
                <div class="col-5">
                  <label for="f-pin" class="form-label small fw-semibold">PIN Code</label>
                  <input type="text" id="f-pin" name="pinCode" inputmode="numeric" class="form-control form-control-sm" value="<?= e($filters['pinCode']) ?>" placeholder="560066">
                </div>
              </div>

              <div>
                <label for="f-area" class="form-label small fw-semibold">Area / Zone</label>
                <input type="text" id="f-area" name="areaName" class="form-control form-control-sm" value="<?= e($filters['areaName']) ?>" placeholder="ITPL Main Road">
              </div>

              <div>
                <label for="f-cat" class="form-label small fw-semibold">Property Category</label>
                <select id="f-cat" name="category" class="form-select form-select-sm">
                  <option value="">All Categories</option>
                  <?php foreach (['residential_plot', 'flat_apartment', 'independent_house', 'commercial'] as $c): ?>
                    <option value="<?= e($c) ?>" <?= $filters['category'] === $c ? 'selected' : '' ?>><?= e(category_label($c)) ?></option>
                  <?php endforeach; ?>
                </select>
              </div>

              <div class="row g-2">
                <div class="col-6">
                  <label for="f-minb" class="form-label small fw-semibold">Min Budget (₹)</label>
                  <input type="number" id="f-minb" name="minBudget" class="form-control form-control-sm" value="<?= e($filters['minBudget']) ?>" placeholder="5000000">
                </div>
                <div class="col-6">
                  <label for="f-maxb" class="form-label small fw-semibold">Max Budget (₹)</label>
                  <input type="number" id="f-maxb" name="maxBudget" class="form-control form-control-sm" value="<?= e($filters['maxBudget']) ?>" placeholder="50000000">
                </div>
              </div>

              <div class="row g-2">
                <div class="col-6">
                  <label for="f-plot" class="form-label small fw-semibold">Min Plot (sqft)</label>
                  <input type="number" id="f-plot" name="minPlotSize" class="form-control form-control-sm" value="<?= e($filters['minPlotSize']) ?>">
                </div>
                <div class="col-6">
                  <label for="f-built" class="form-label small fw-semibold">Min Built-up</label>
                  <input type="number" id="f-built" name="minBuiltUpArea" class="form-control form-control-sm" value="<?= e($filters['minBuiltUpArea']) ?>">
                </div>
              </div>

              <div>
                <label for="f-facing" class="form-label small fw-semibold">Facing Direction</label>
                <select id="f-facing" name="facingDirection" class="form-select form-select-sm">
                  <option value="">Any Direction</option>
                  <?php foreach (['North', 'South', 'East', 'West', 'North-East', 'North-West', 'South-East', 'South-West'] as $dir): ?>
                    <option value="<?= e($dir) ?>" <?= $filters['facingDirection'] === $dir ? 'selected' : '' ?>><?= e($dir) ?></option>
                  <?php endforeach; ?>
                </select>
              </div>

              <div>
                <label for="f-const" class="form-label small fw-semibold">Construction Status</label>
                <select id="f-const" name="constructionStatus" class="form-select form-select-sm">
                  <option value="">Any Status</option>
                  <option value="ready_to_move" <?= $filters['constructionStatus'] === 'ready_to_move' ? 'selected' : '' ?>>Ready to Move</option>
                  <option value="under_construction" <?= $filters['constructionStatus'] === 'under_construction' ? 'selected' : '' ?>>Under Construction</option>
                </select>
              </div>

              <div>
                <label for="f-neg" class="form-label small fw-semibold">Pricing Type</label>
                <select id="f-neg" name="isNegotiable" class="form-select form-select-sm">
                  <option value="">Any Pricing</option>
                  <option value="true" <?= $filters['isNegotiable'] === 'true' ? 'selected' : '' ?>>Negotiable Only</option>
                  <option value="false" <?= $filters['isNegotiable'] === 'false' ? 'selected' : '' ?>>Fixed Price Only</option>
                </select>
              </div>

              <div>
                <label for="f-sort" class="form-label small fw-semibold">Sort By</label>
                <select id="f-sort" name="sort" class="form-select form-select-sm">
                  <option value="featured" <?= $filters['sort'] === 'featured' ? 'selected' : '' ?>>Featured Properties</option>
                  <option value="latest" <?= $filters['sort'] === 'latest' ? 'selected' : '' ?>>Latest Listings</option>
                  <option value="price_asc" <?= $filters['sort'] === 'price_asc' ? 'selected' : '' ?>>Lowest Price</option>
                  <option value="price_desc" <?= $filters['sort'] === 'price_desc' ? 'selected' : '' ?>>Highest Price</option>
                </select>
              </div>

              <div class="d-grid gap-2">
                <button type="submit" class="btn btn-navy btn-sm fw-semibold">Apply Filters</button>
                <a href="/properties.php" class="btn btn-outline-secondary btn-sm">Reset Filters</a>
              </div>
            </form>
          </search>
        </div>
      </div>
    </aside>

    <!-- Results Column -->
    <section class="col-lg-9" aria-label="Search results">
      <div class="d-flex justify-content-between align-items-center mb-3">
        <span class="small text-muted">
          Showing <strong><?= count($properties) ?></strong> verified listing<?= count($properties) === 1 ? '' : 's' ?>
        </span>
      </div>

      <?php if (!$res['ok']): ?>
        <div class="alert alert-warning"><?= e($res['error'] ?? 'Could not load properties') ?></div>
      <?php elseif (empty($properties)): ?>
        <div class="card border-0 shadow-sm p-5 text-center">
          <i class="bi bi-building-slash fs-1 text-muted mb-2" aria-hidden="true"></i>
          <h2 class="h5 text-navy fw-bold">No Matching Verified Properties</h2>
          <p class="text-muted small mb-3">Try broadening your budget range or clearing city/PIN filters.</p>
          <div><a href="/properties.php" class="btn btn-navy btn-sm">Show All Active Properties</a></div>
        </div>
      <?php else: ?>
        <div class="row g-4">
          <?php foreach ($properties as $prop): ?>
            <div class="col-md-6 col-xl-4">
              <?php render_property_card($prop); ?>
            </div>
          <?php endforeach; ?>
        </div>
      <?php endif; ?>
    </section>
  </div>
</div>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
