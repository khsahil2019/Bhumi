<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/api.php';

$propId = trim((string)($_GET['id'] ?? ''));
if ($propId === '') {
    header('Location: /properties.php');
    exit;
}

// Handle POST Actions: Wishlist toggle or Enquiry submission
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!pn_verify_csrf($_POST['csrf_token'] ?? null)) {
        pn_flash('danger', 'Security token mismatch. Please try again.');
        header('Location: /property.php?id=' . urlencode($propId));
        exit;
    }

    if (!pn_is_logged_in()) {
        pn_flash('warning', 'Please sign in as a Buyer to save properties or submit enquiries.');
        header('Location: /auth.php?mode=login&redirect=' . urlencode('/property.php?id=' . $propId));
        exit;
    }

    $action = $_POST['action'] ?? '';
    if ($action === 'wishlist_add') {
        $r = pn_api_request('POST', '/properties/wishlist/' . urlencode($propId), []);
        pn_flash($r['ok'] ? 'success' : 'danger', $r['ok'] ? 'Saved to your wishlist with price-change alerts.' : ($r['error'] ?? 'Could not save'));
    } elseif ($action === 'wishlist_remove') {
        $r = pn_api_request('DELETE', '/properties/wishlist/' . urlencode($propId));
        pn_flash($r['ok'] ? 'info' : 'danger', $r['ok'] ? 'Removed from wishlist.' : ($r['error'] ?? 'Could not remove'));
    } elseif ($action === 'submit_enquiry') {
        $payload = [
            'propertyId' => $propId,
            'enquiryType' => (string)($_POST['enquiryType'] ?? 'enquire_now'),
            'message' => trim((string)($_POST['message'] ?? '')),
        ];
        $visitDate = trim((string)($_POST['preferredVisitDate'] ?? ''));
        if ($payload['enquiryType'] === 'schedule_site_visit' && $visitDate !== '') {
            $payload['preferredVisitDate'] = gmdate('Y-m-d\TH:i:s\Z', strtotime($visitDate));
        }
        $r = pn_api_request('POST', '/enquiries', $payload);
        if ($r['ok']) {
            $leadCode = $r['data']['lead']['lead_code'] ?? 'Submitted';
            pn_flash('success', "Enquiry received for Admin review! Your Lead ID is {$leadCode}. Our Admin will assign an authorized broker and approve any requested site visit.");
        } else {
            pn_flash('danger', $r['error'] ?? 'Could not submit enquiry');
        }
    }

    header('Location: /property.php?id=' . urlencode($propId));
    exit;
}

$propRes = pn_api_request('GET', '/properties/public/' . urlencode($propId));
$prop = $propRes['ok'] && is_array($propRes['data']) ? $propRes['data'] : null;

$inWishlist = false;
if ($prop && pn_is_logged_in()) {
    $wlRes = pn_api_request('GET', '/properties/wishlist');
    if ($wlRes['ok'] && is_array($wlRes['data'])) {
        foreach ($wlRes['data'] as $w) {
            if (($w['id'] ?? '') === $prop['id']) {
                $inWishlist = true;
                break;
            }
        }
    }
}

$pageTitle = $prop ? ($prop['title'] . ' | Property Network') : 'Property Details | Property Network';
$activePage = 'properties';
require_once __DIR__ . '/includes/header.php';
?>

<div class="container py-4">
  <nav aria-label="Breadcrumb" class="mb-3">
    <ol class="breadcrumb small">
      <li class="breadcrumb-item"><a href="/index.php">Introduction</a></li>
      <li class="breadcrumb-item"><a href="/properties.php">Properties</a></li>
      <li class="breadcrumb-item active" aria-current="page"><?= e($prop['property_code'] ?? 'Details') ?></li>
    </ol>
  </nav>

  <?php if (!$prop): ?>
    <div class="alert alert-warning">
      This property is not publicly available or does not exist.
      <a href="/properties.php" class="alert-link">Browse approved properties</a>.
    </div>
  <?php else:
    $images = $prop['images'] ?? [];
    if (empty($images)) {
        $images = [['image_url' => 'https://images.unsplash.com/photo-1600585154340-be6161a56a0c?w=1200', 'caption' => $prop['title']]];
    }
    $amenities = is_array($prop['amenities'] ?? null) ? $prop['amenities'] : [];
    $nearby = is_array($prop['nearby_facilities'] ?? null) ? $prop['nearby_facilities'] : [];
    $docs = is_array($prop['public_documents'] ?? null) ? $prop['public_documents'] : [];
  ?>
    <div class="row g-4">
      <div class="col-lg-8">
        <!-- Gallery Carousel -->
        <div id="propCarousel" class="carousel slide rounded-4 overflow-hidden shadow-sm mb-4 bg-dark">
          <div class="carousel-inner">
            <?php foreach ($images as $i => $img): ?>
              <div class="carousel-item <?= $i === 0 ? 'active' : '' ?>">
                <img
                  src="<?= e($img['image_url']) ?>"
                  class="d-block w-100"
                  alt="<?= e($img['caption'] ?: $prop['title']) ?>"
                  style="height: 390px; object-fit: cover;"
                >
              </div>
            <?php endforeach; ?>
          </div>
          <?php if (count($images) > 1): ?>
            <button class="carousel-control-prev" type="button" data-bs-target="#propCarousel" data-bs-slide="prev" aria-label="Previous image">
              <span class="carousel-control-prev-icon" aria-hidden="true"></span>
            </button>
            <button class="carousel-control-next" type="button" data-bs-target="#propCarousel" data-bs-slide="next" aria-label="Next image">
              <span class="carousel-control-next-icon" aria-hidden="true"></span>
            </button>
          <?php endif; ?>
        </div>

        <?php if (count($images) > 1): ?>
          <div class="d-flex gap-2 overflow-auto mb-4 pb-1">
            <?php foreach ($images as $i => $img): ?>
              <button type="button" class="btn p-0 border rounded-3 overflow-hidden pn-thumb-btn" data-slide-idx="<?= (int)$i ?>" aria-label="View image <?= (int)($i + 1) ?>">
                <img src="<?= e($img['image_url']) ?>" alt="" width="110" height="72" style="object-fit: cover;">
              </button>
            <?php endforeach; ?>
          </div>
        <?php endif; ?>

        <!-- Core Overview -->
        <div class="card border-0 shadow-sm mb-4">
          <div class="card-body p-4">
            <div class="d-flex flex-wrap gap-2 mb-2">
              <span class="badge bg-navy text-gold"><?= e($prop['property_code']) ?></span>
              <span class="badge bg-light text-dark border"><?= e(category_label((string)$prop['category'])) ?></span>
              <span class="badge text-bg-success"><?= e(strtoupper((string)$prop['availability_status'])) ?></span>
              <span class="badge text-bg-secondary"><?= e(ucwords(str_replace('_', ' ', (string)$prop['construction_status']))) ?></span>
            </div>

            <h1 class="h3 font-display fw-bold text-navy mb-2"><?= e($prop['title']) ?></h1>
            <p class="text-muted mb-3">
              <i class="bi bi-geo-alt-fill text-gold me-1" aria-hidden="true"></i>
              <strong>Approximate Location:</strong> <?= e($prop['approximate_location']) ?> &bull;
              <?= e($prop['locality']) ?>, <?= e($prop['city']) ?>, <?= e($prop['state']) ?> - <?= e($prop['pin_code']) ?>
            </p>

            <h2 class="h6 fw-bold text-navy">Property Description</h2>
            <p class="text-secondary"><?= nl2br(e($prop['description'])) ?></p>

            <hr class="my-4">
            <h2 class="h6 fw-bold text-navy mb-3">Key Specifications</h2>
            <div class="row g-3 small">
              <?php if (!empty($prop['plot_size_sqft'])): ?>
                <div class="col-6 col-md-4"><div class="p-2 bg-light rounded"><strong>Plot Area:</strong><br><?= e(number_format((float)$prop['plot_size_sqft'])) ?> sq.ft</div></div>
              <?php endif; ?>
              <?php if (!empty($prop['built_up_area_sqft'])): ?>
                <div class="col-6 col-md-4"><div class="p-2 bg-light rounded"><strong>Built-Up Area:</strong><br><?= e(number_format((float)$prop['built_up_area_sqft'])) ?> sq.ft</div></div>
              <?php endif; ?>
              <?php if (!empty($prop['dimensions'])): ?>
                <div class="col-6 col-md-4"><div class="p-2 bg-light rounded"><strong>Dimensions:</strong><br><?= e($prop['dimensions']) ?></div></div>
              <?php endif; ?>
              <?php if (!empty($prop['facing_direction'])): ?>
                <div class="col-6 col-md-4"><div class="p-2 bg-light rounded"><strong>Facing:</strong><br><?= e($prop['facing_direction']) ?></div></div>
              <?php endif; ?>
              <?php if (!empty($prop['road_width_ft'])): ?>
                <div class="col-6 col-md-4"><div class="p-2 bg-light rounded"><strong>Road Width:</strong><br><?= e((string)$prop['road_width_ft']) ?> ft</div></div>
              <?php endif; ?>
              <div class="col-6 col-md-4"><div class="p-2 bg-light rounded"><strong>Negotiable:</strong><br><?= !empty($prop['is_negotiable']) ? 'Yes' : 'Fixed Price' ?></div></div>
            </div>

            <?php if (!empty($amenities)): ?>
              <hr class="my-4">
              <h2 class="h6 fw-bold text-navy mb-2">Approved Amenities</h2>
              <div class="d-flex flex-wrap gap-2">
                <?php foreach ($amenities as $a): ?>
                  <span class="badge rounded-pill text-bg-light border px-3 py-2">
                    <i class="bi bi-check2 text-success me-1" aria-hidden="true"></i><?= e((string)$a) ?>
                  </span>
                <?php endforeach; ?>
              </div>
            <?php endif; ?>

            <?php if (!empty($nearby)): ?>
              <hr class="my-4">
              <h2 class="h6 fw-bold text-navy mb-2">Nearby Facilities</h2>
              <ul class="list-unstyled row g-2 small mb-0">
                <?php foreach ($nearby as $nf): ?>
                  <li class="col-md-6"><i class="bi bi-pin-map text-gold me-2" aria-hidden="true"></i><?= e((string)$nf) ?></li>
                <?php endforeach; ?>
              </ul>
            <?php endif; ?>

            <?php if (!empty($docs)): ?>
              <hr class="my-4">
              <h2 class="h6 fw-bold text-navy mb-2">Public Approved Documents</h2>
              <ul class="list-group list-group-flush small">
                <?php foreach ($docs as $d): ?>
                  <li class="list-group-item d-flex justify-content-between align-items-center px-0">
                    <span><?= e($d['title']) ?> (<?= e($d['document_type']) ?>)</span>
                    <a href="<?= e($d['file_url']) ?>" target="_blank" rel="noopener" class="btn btn-sm btn-outline-primary">View</a>
                  </li>
                <?php endforeach; ?>
              </ul>
            <?php endif; ?>

            <?php if (!empty($prop['approx_latitude']) && !empty($prop['approx_longitude'])):
              $lat = (float)$prop['approx_latitude'];
              $lon = (float)$prop['approx_longitude'];
              $bbox = ($lon - 0.02) . ',' . ($lat - 0.02) . ',' . ($lon + 0.02) . ',' . ($lat + 0.02);
            ?>
              <hr class="my-4">
              <h2 class="h6 fw-bold text-navy mb-2">Approximate Neighborhood Map (Privacy-Rounded Grid)</h2>
              <iframe
                title="Approximate property location map"
                width="100%"
                height="260"
                class="rounded-3 border"
                loading="lazy"
                src="https://www.openstreetmap.org/export/embed.html?bbox=<?= e($bbox) ?>&layer=mapnik"
              ></iframe>
            <?php endif; ?>
          </div>
        </div>
      </div>

      <!-- Right Action Column -->
      <aside class="col-lg-4">
        <div class="card border-0 shadow-sm sticky-lg-top" style="top: 82px;">
          <div class="card-body p-4">
            <div class="small text-muted">Approved Asking Price</div>
            <div class="display-6 fw-bold text-navy mb-1"><?= e(format_inr($prop['asking_price'])) ?></div>
            <div class="small mb-3">
              <span class="badge bg-gold text-navy"><?= !empty($prop['is_negotiable']) ? 'Negotiable' : 'Fixed Price' ?></span>
            </div>

            <!-- 4 Required Buyer Enquiry CTAs -->
            <div class="d-grid gap-2 mb-3">
              <button
                type="button"
                class="btn btn-navy fw-semibold"
                data-open-dialog="dlg-enquiry"
                data-enquiry-type="enquire_now"
                data-enquiry-label="Enquire Now"
              >
                <i class="bi bi-chat-dots me-2" aria-hidden="true"></i>Enquire Now
              </button>
              <button
                type="button"
                class="btn btn-gold fw-semibold"
                data-open-dialog="dlg-enquiry"
                data-enquiry-type="schedule_site_visit"
                data-enquiry-label="Schedule Site Visit"
              >
                <i class="bi bi-calendar-check me-2" aria-hidden="true"></i>Schedule Site Visit
              </button>
              <button
                type="button"
                class="btn btn-outline-primary"
                data-open-dialog="dlg-enquiry"
                data-enquiry-type="request_callback"
                data-enquiry-label="Request Callback"
              >
                <i class="bi bi-telephone-inbound me-2" aria-hidden="true"></i>Request Callback
              </button>
              <button
                type="button"
                class="btn btn-outline-secondary"
                data-open-dialog="dlg-enquiry"
                data-enquiry-type="more_info"
                data-enquiry-label="Ask for More Information"
              >
                <i class="bi bi-info-circle me-2" aria-hidden="true"></i>Ask for More Information
              </button>
            </div>

            <!-- Wishlist & Compare -->
            <div class="d-flex gap-2 mb-3">
              <form method="POST" action="/property.php?id=<?= urlencode((string)$prop['id']) ?>" class="flex-grow-1">
                <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
                <input type="hidden" name="action" value="<?= $inWishlist ? 'wishlist_remove' : 'wishlist_add' ?>">
                <button type="submit" class="btn btn-sm w-100 <?= $inWishlist ? 'btn-danger' : 'btn-outline-danger' ?>">
                  <i class="bi <?= $inWishlist ? 'bi-heart-fill' : 'bi-heart' ?> me-1" aria-hidden="true"></i>
                  <?= $inWishlist ? 'Saved in Wishlist' : 'Add to Wishlist' ?>
                </button>
              </form>
              <a href="/compare.php?ids=<?= urlencode((string)$prop['id']) ?>" class="btn btn-sm btn-outline-dark">
                <i class="bi bi-columns-gap me-1" aria-hidden="true"></i>Compare
              </a>
            </div>

            <div class="alert alert-light border small mb-3">
              <strong class="text-navy d-block mb-1"><i class="bi bi-shield-lock-fill text-gold me-1" aria-hidden="true"></i>Buyer Privacy &amp; Admin Verification Rule</strong>
              Owner name, phone, email, exact plot number, private title deeds, and internal broker base prices are strictly hidden. Every enquiry goes to Sahil/Admin for verification before an authorized broker or exact visit location is released.
            </div>

            <!-- Interactive Pre-filled EMI Estimate for This Property -->
            <div class="p-3 bg-light rounded-3 border small">
              <div class="fw-bold text-navy mb-2"><i class="bi bi-calculator text-gold me-1" aria-hidden="true"></i>Quick Loan Estimator</div>
              <input type="hidden" id="emi-price" value="<?= e((string)$prop['asking_price']) ?>">
              <div class="d-flex justify-content-between mb-1">
                <label for="emi-down">Down Payment (<span id="emi-down-label">20%</span>)</label>
                <span class="fw-semibold" id="emi-loan-out"></span>
              </div>
              <input type="range" id="emi-down" class="form-range" min="10" max="60" step="5" value="20">
              <div class="d-flex justify-content-between align-items-center pt-1">
                <span class="text-muted">Est. EMI (8.5%, 20 yrs):</span>
                <strong id="emi-monthly-out" class="text-navy"></strong>
              </div>
            </div>
          </div>
        </div>
      </aside>
    </div>

    <!-- Native <dialog> for Submitting Enquiry / Callback / Site Visit -->
    <dialog id="dlg-enquiry" class="pn-dialog" aria-labelledby="enquiry-dialog-title">
      <div class="d-flex justify-content-between align-items-center mb-3">
        <h1 id="enquiry-dialog-title" class="h5 fw-bold text-navy mb-0">Enquire Now</h1>
        <button type="button" class="btn-close" data-close-dialog aria-label="Close dialog"></button>
      </div>
      <form method="POST" action="/property.php?id=<?= urlencode((string)$prop['id']) ?>" class="d-grid gap-3">
        <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
        <input type="hidden" name="action" value="submit_enquiry">
        <input type="hidden" name="enquiryType" value="enquire_now">

        <p class="small text-muted mb-0">
          Property: <strong><?= e($prop['property_code']) ?> &mdash; <?= e($prop['title']) ?></strong>
        </p>

        <div id="visit-date-wrapper" class="d-none">
          <label for="enq-visit-date" class="form-label small fw-semibold">Preferred Site Visit Date &amp; Time</label>
          <input type="datetime-local" id="enq-visit-date" name="preferredVisitDate" class="form-control">
        </div>

        <div>
          <label for="enq-message" class="form-label small fw-semibold">Message / Questions</label>
          <textarea id="enq-message" name="message" class="form-control" rows="3" required placeholder="Share preferred time, financing notes, or questions..."></textarea>
        </div>

        <?php if (!pn_is_logged_in()): ?>
          <div class="alert alert-warning small mb-0">
            You will be prompted to sign in as a Buyer so your unique Lead ID can be tracked in your account.
          </div>
        <?php endif; ?>

        <div class="d-flex justify-content-end gap-2">
          <button type="button" class="btn btn-outline-secondary" data-close-dialog>Cancel</button>
          <button type="submit" class="btn btn-navy fw-semibold">Submit Enquiry</button>
        </div>
      </form>
    </dialog>
  <?php endif; ?>
</div>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
