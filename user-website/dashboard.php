<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/api.php';
require_once __DIR__ . '/includes/property_card.php';

if (!pn_is_logged_in()) {
    pn_flash('warning', 'Please sign in to access your Buyer Account dashboard.');
    header('Location: /auth.php?mode=login&redirect=/dashboard.php');
    exit;
}

$tab = (string)($_GET['tab'] ?? 'enquiries');

// Handle Dashboard Form Mutations
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!pn_verify_csrf($_POST['csrf_token'] ?? null)) {
        pn_flash('danger', 'Invalid CSRF token.');
        header('Location: /dashboard.php?tab=' . urlencode($tab));
        exit;
    }

    $action = (string)($_POST['action'] ?? '');
    if ($action === 'remove_wishlist') {
        $pid = (string)($_POST['propertyId'] ?? '');
        pn_api_request('DELETE', '/properties/wishlist/' . urlencode($pid));
        pn_flash('info', 'Property removed from wishlist.');
    } elseif ($action === 'submit_kyc') {
        if (empty($_POST['consentAccepted'])) {
            pn_flash('danger', 'You must accept encrypted KYC consent before uploading.');
        } else {
            $multipart = [
                'documentType' => (string)($_POST['documentType'] ?? 'pan_card'),
                'documentNumber' => trim((string)($_POST['documentNumber'] ?? '')),
                'consentAccepted' => 'true',
                'purpose' => trim((string)($_POST['purpose'] ?? 'Transaction compliance verification')),
            ];
            if (!empty($_FILES['document']['tmp_name']) && is_uploaded_file($_FILES['document']['tmp_name'])) {
                $multipart['document'] = new CURLFile(
                    $_FILES['document']['tmp_name'],
                    $_FILES['document']['type'] ?: 'application/octet-stream',
                    $_FILES['document']['name']
                );
            } else {
                $multipart['simulatedContent'] = 'KYC:' . $multipart['documentType'] . ':' . $multipart['documentNumber'];
            }
            $r = pn_api_request('POST', '/kyc/submit', null, null, $multipart);
            pn_flash($r['ok'] ? 'success' : 'danger', $r['ok'] ? 'KYC document encrypted and submitted for compliance review.' : ($r['error'] ?? 'KYC submission failed'));
        }
        $tab = 'kyc';
    } elseif ($action === 'update_profile') {
        $r = pn_api_request('PATCH', '/auth/profile', [
            'fullName' => trim((string)($_POST['fullName'] ?? '')),
            'addressLine' => trim((string)($_POST['addressLine'] ?? '')),
            'city' => trim((string)($_POST['city'] ?? '')),
            'state' => trim((string)($_POST['state'] ?? '')),
            'pinCode' => trim((string)($_POST['pinCode'] ?? '')),
            'preferredLanguage' => trim((string)($_POST['preferredLanguage'] ?? 'en')),
        ]);
        if ($r['ok']) {
            $_SESSION['pn_user']['fullName'] = trim((string)($_POST['fullName'] ?? $_SESSION['pn_user']['fullName']));
            pn_flash('success', 'Profile updated.');
        } else {
            pn_flash('danger', $r['error'] ?? 'Could not update profile');
        }
        $tab = 'profile';
    } elseif ($action === 'change_password') {
        $r = pn_api_request('POST', '/auth/change-password', [
            'currentPassword' => (string)($_POST['currentPassword'] ?? ''),
            'newPassword' => (string)($_POST['newPassword'] ?? ''),
        ]);
        pn_flash($r['ok'] ? 'success' : 'danger', $r['ok'] ? 'Password changed successfully.' : ($r['error'] ?? 'Password update failed'));
        $tab = 'profile';
    } elseif ($action === 'mark_all_read') {
        pn_api_request('POST', '/notifications/read-all', []);
        pn_flash('success', 'All notifications marked as read.');
        $tab = 'notifications';
    } elseif ($action === 'create_ticket') {
        $r = pn_api_request('POST', '/support', [
            'category' => (string)($_POST['category'] ?? 'general'),
            'subject' => trim((string)($_POST['subject'] ?? '')),
            'description' => trim((string)($_POST['description'] ?? '')),
            'priority' => (string)($_POST['priority'] ?? 'medium'),
        ]);
        pn_flash($r['ok'] ? 'success' : 'danger', $r['ok'] ? 'Support ticket created.' : ($r['error'] ?? 'Failed'));
        $tab = 'support';
    }

    header('Location: /dashboard.php?tab=' . urlencode($tab));
    exit;
}

// Fetch Buyer Account Data
$meRes = pn_api_request('GET', '/auth/me');
if ($meRes['status'] === 401) {
    unset($_SESSION['pn_token'], $_SESSION['pn_user']);
    pn_flash('warning', 'Your session expired. Please sign in again.');
    header('Location: /auth.php?mode=login');
    exit;
}

$me = $meRes['data'] ?? pn_current_user();
$enquiries = (pn_api_request('GET', '/enquiries/my')['data'] ?? []) ?: [];
$wishlist = (pn_api_request('GET', '/properties/wishlist')['data'] ?? []) ?: [];
$homeData = (pn_api_request('GET', '/properties/home')['data'] ?? []) ?: [];
$recentlyViewed = $homeData['recentlyViewed'] ?? [];
$bookings = (pn_api_request('GET', '/bookings')['data'] ?? []) ?: [];
$transactions = (pn_api_request('GET', '/transactions')['data'] ?? []) ?: [];
$kycDocs = (pn_api_request('GET', '/kyc/my')['data'] ?? []) ?: [];
$notifRes = pn_api_request('GET', '/notifications');
$notifications = ($notifRes['data'] ?? []) ?: [];
$unreadCount = (int)($notifRes['raw']['unreadCount'] ?? 0);
$tickets = (pn_api_request('GET', '/support/my')['data'] ?? []) ?: [];

$pageTitle = 'My Buyer Account | Property Network';
$activePage = 'dashboard';
require_once __DIR__ . '/includes/header.php';
?>

<div class="container py-4">
  <div class="card border-0 shadow-sm bg-navy text-white rounded-4 mb-4">
    <div class="card-body p-4 d-flex flex-wrap justify-content-between align-items-center gap-3">
      <div>
        <span class="badge bg-gold text-navy mb-1"><?= e($me['buyer_code'] ?? 'BUYER') ?></span>
        <h1 class="h3 font-display fw-bold mb-1">Welcome, <?= e($me['full_name'] ?? $me['fullName'] ?? 'Buyer') ?></h1>
        <p class="small text-white-50 mb-0">
          <?= e($me['email'] ?? '') ?> &bull; <?= e($me['phone'] ?? '') ?> &bull;
          KYC Status: <strong class="text-gold"><?= e(strtoupper((string)($me['buyer_kyc_status'] ?? 'not_submitted'))) ?></strong>
        </p>
      </div>
      <div class="d-flex gap-2">
        <a href="/properties.php" class="btn btn-gold btn-sm fw-semibold">Explore Properties</a>
        <a href="/compare.php" class="btn btn-outline-light btn-sm">Compare</a>
      </div>
    </div>
  </div>

  <!-- Navigation Tabs -->
  <ul class="nav nav-tabs mb-4 flex-nowrap overflow-auto">
    <?php
    $tabs = [
      'enquiries' => ['Enquiries & Site Visits', count($enquiries)],
      'wishlist' => ['Wishlist', count($wishlist)],
      'recently' => ['Recently Viewed', count($recentlyViewed)],
      'deals' => ['Bookings & Deals', count($bookings) + count($transactions)],
      'kyc' => ['Encrypted KYC', count($kycDocs)],
      'notifications' => ['Notifications', $unreadCount],
      'profile' => ['Profile & Security', null],
      'support' => ['Support', count($tickets)],
    ];
    foreach ($tabs as $key => [$label, $badge]): ?>
      <li class="nav-item">
        <a class="nav-link text-nowrap <?= $tab === $key ? 'active fw-bold text-navy' : 'text-secondary' ?>" href="/dashboard.php?tab=<?= e($key) ?>">
          <?= e($label) ?>
          <?php if ($badge !== null && $badge > 0): ?>
            <span class="badge rounded-pill bg-navy text-white ms-1"><?= (int)$badge ?></span>
          <?php endif; ?>
        </a>
      </li>
    <?php endforeach; ?>
  </ul>

  <?php if ($tab === 'enquiries'): ?>
    <div class="card border-0 shadow-sm">
      <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">My Enquiries, Lead Tracking &amp; Site Visits</h2></div>
      <div class="card-body">
        <?php if (empty($enquiries)): ?>
          <p class="text-muted small mb-0">You have not submitted any property enquiries yet. <a href="/properties.php">Browse verified properties</a>.</p>
        <?php else: ?>
          <div class="table-responsive">
            <table class="table align-middle">
              <thead><tr><th scope="col">Lead ID</th><th scope="col">Property</th><th scope="col">Type &amp; Site Visits</th><th scope="col">Assigned Broker</th><th scope="col">Status</th><th scope="col">Date</th></tr></thead>
              <tbody>
                <?php foreach ($enquiries as $enq): ?>
                  <tr>
                    <td class="fw-bold text-navy"><?= e($enq['lead_code'] ?? $enq['enquiry_code']) ?></td>
                    <td class="small">
                      <a href="/property.php?id=<?= urlencode((string)$enq['property_id']) ?>" class="fw-semibold text-decoration-none">
                        <?= e($enq['property_code'] . ' - ' . $enq['property_title']) ?>
                      </a>
                      <div class="text-muted"><?= e($enq['city']) ?> &bull; <?= e(format_inr($enq['asking_price'])) ?></div>
                    </td>
                    <td class="small">
                      <div class="fw-semibold"><?= e(ucwords(str_replace('_', ' ', (string)$enq['enquiry_type']))) ?></div>
                      <?php if (!empty($enq['site_visits']) && is_array($enq['site_visits'])): ?>
                        <?php foreach ($enq['site_visits'] as $sv): ?>
                          <?php
                            $svStatus = (string)($sv['status'] ?? 'requested');
                            $svBadge = match ($svStatus) {
                              'approved', 'rescheduled', 'confirmed', 'completed' => 'text-bg-success',
                              'rejected', 'cancelled' => 'text-bg-danger',
                              default => 'text-bg-warning text-dark',
                            };
                          ?>
                          <div class="mt-2 p-2 rounded bg-light border">
                            <div class="d-flex justify-content-between align-items-center gap-2">
                              <span class="badge <?= $svBadge ?>"><?= e(strtoupper(str_replace('_', ' ', $svStatus))) ?></span>
                              <span class="text-muted"><?= e(date('d M Y, h:i A', strtotime((string)($sv['approved_date'] ?? $sv['scheduled_at'] ?? $sv['requested_date'] ?? 'now')))) ?></span>
                            </div>
                            <?php if (!empty($sv['admin_notes'])): ?>
                              <div class="text-muted mt-1">Admin Note: <?= e((string)$sv['admin_notes']) ?></div>
                            <?php endif; ?>
                            <?php if (!empty($sv['exact_location_released']) && !empty($sv['approved_location']) && is_array($sv['approved_location'])): ?>
                              <div class="text-success fw-semibold mt-1">
                                <i class="bi bi-geo-alt-fill me-1" aria-hidden="true"></i>Exact Location Released:
                                <?= e((string)($sv['approved_location']['exact_address'] ?? '')) ?>
                                <?php if (!empty($sv['approved_location']['exact_plot_number'])): ?>
                                  (Plot <?= e((string)$sv['approved_location']['exact_plot_number']) ?>)
                                <?php endif; ?>
                              </div>
                            <?php elseif (in_array($svStatus, ['requested', 'scheduled'], true)): ?>
                              <div class="text-muted mt-1"><i class="bi bi-lock-fill me-1" aria-hidden="true"></i>Exact address &amp; plot locked until Admin approves visit.</div>
                            <?php endif; ?>
                          </div>
                        <?php endforeach; ?>
                      <?php endif; ?>
                    </td>
                    <td class="small">
                      <?= e($enq['assigned_broker_name'] ?? 'Pending Admin Review & Assignment') ?>
                      <?php if (!empty($enq['assigned_broker_phone'])): ?>
                        <div class="text-muted"><?= e($enq['assigned_broker_phone']) ?></div>
                      <?php endif; ?>
                    </td>
                    <td>
                      <?php
                        $leadStatus = (string)($enq['lead_status'] ?? 'new_admin_review');
                        $leadBadge = match ($leadStatus) {
                          'new_admin_review' => 'bg-warning text-dark',
                          'assigned', 'contacted', 'visit_scheduled', 'visit_completed', 'negotiating' => 'bg-primary',
                          'won', 'converted' => 'bg-success',
                          'lost', 'duplicate' => 'bg-secondary',
                          default => 'bg-navy',
                        };
                      ?>
                      <span class="badge <?= $leadBadge ?>"><?= e(strtoupper(str_replace('_', ' ', $leadStatus))) ?></span>
                    </td>
                    <td class="small text-muted"><?= e(date('d M Y', strtotime((string)$enq['created_at']))) ?></td>
                  </tr>
                <?php endforeach; ?>
              </tbody>
            </table>
          </div>
        <?php endif; ?>
      </div>
    </div>

  <?php elseif ($tab === 'wishlist'): ?>
    <?php if (empty($wishlist)): ?>
      <div class="alert alert-info">Your wishlist is empty. Save properties to track price changes and compare them.</div>
    <?php else: ?>
      <form action="/compare.php" method="GET" class="mb-3">
        <div class="d-flex justify-content-between align-items-center mb-3">
          <h2 class="h5 fw-bold text-navy mb-0">Saved Properties (<?= count($wishlist) ?>)</h2>
          <a href="/compare.php?ids=<?= urlencode(implode(',', array_slice(array_column($wishlist, 'id'), 0, 4))) ?>" class="btn btn-gold btn-sm fw-semibold">
            <i class="bi bi-columns-gap me-1" aria-hidden="true"></i>Compare Shortlisted
          </a>
        </div>
      </form>
      <div class="row g-4">
        <?php foreach ($wishlist as $prop): ?>
          <div class="col-md-6 col-lg-4">
            <?php render_property_card($prop); ?>
            <form method="POST" action="/dashboard.php?tab=wishlist" class="mt-2">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="action" value="remove_wishlist">
              <input type="hidden" name="propertyId" value="<?= e($prop['id']) ?>">
              <button type="submit" class="btn btn-sm btn-outline-danger w-100">Remove from Wishlist</button>
            </form>
          </div>
        <?php endforeach; ?>
      </div>
    <?php endif; ?>

  <?php elseif ($tab === 'recently'): ?>
    <?php if (empty($recentlyViewed)): ?>
      <div class="alert alert-light border">No recently viewed properties yet.</div>
    <?php else: ?>
      <div class="row g-4">
        <?php foreach ($recentlyViewed as $prop): ?>
          <div class="col-md-6 col-lg-4"><?php render_property_card($prop); ?></div>
        <?php endforeach; ?>
      </div>
    <?php endif; ?>

  <?php elseif ($tab === 'deals'): ?>
    <div class="row g-4">
      <div class="col-lg-6">
        <div class="card border-0 shadow-sm h-100">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Booking Requests</h2></div>
          <div class="card-body">
            <?php if (empty($bookings)): ?>
              <p class="small text-muted mb-0">No booking requests found.</p>
            <?php else: ?>
              <?php foreach ($bookings as $b): ?>
                <div class="border-bottom pb-2 mb-2 small">
                  <strong class="text-navy"><?= e($b['booking_code']) ?></strong> &bull; <?= e($b['property_title']) ?>
                  <div>Agreed Price: <?= e(format_inr($b['agreed_sale_price'])) ?> | Status: <span class="badge bg-secondary"><?= e($b['status']) ?></span></div>
                </div>
              <?php endforeach; ?>
            <?php endif; ?>
          </div>
        </div>
      </div>
      <div class="col-lg-6">
        <div class="card border-0 shadow-sm h-100">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Verified Deals &amp; Registry Stages</h2></div>
          <div class="card-body">
            <?php if (empty($transactions)): ?>
              <p class="small text-muted mb-0">No active transactions yet.</p>
            <?php else: ?>
              <?php foreach ($transactions as $t): ?>
                <div class="border-bottom pb-2 mb-2 small">
                  <strong class="text-navy"><?= e($t['transaction_code']) ?></strong> &bull; <?= e($t['property_title']) ?>
                  <div>Sale Price: <?= e(format_inr($t['agreed_sale_price'])) ?> | Stage: <span class="badge bg-navy"><?= e($t['stage']) ?></span></div>
                </div>
              <?php endforeach; ?>
            <?php endif; ?>
          </div>
        </div>
      </div>
    </div>

  <?php elseif ($tab === 'kyc'): ?>
    <div class="row g-4">
      <div class="col-lg-5">
        <div class="card border-0 shadow-sm">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Submit Encrypted KYC Document</h2></div>
          <div class="card-body">
            <form method="POST" action="/dashboard.php?tab=kyc" enctype="multipart/form-data" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="action" value="submit_kyc">
              <div>
                <label for="kyc-type" class="form-label small fw-semibold">Document Type</label>
                <select id="kyc-type" name="documentType" class="form-select form-select-sm">
                  <option value="pan_card">PAN Card</option>
                  <option value="identity_proof">Identity Verification Document</option>
                  <option value="address_proof">Address Proof</option>
                  <option value="financial_eligibility">Financial Eligibility Proof</option>
                </select>
              </div>
              <div>
                <label for="kyc-num" class="form-label small fw-semibold">Document Number</label>
                <input type="text" id="kyc-num" name="documentNumber" class="form-control form-control-sm" required placeholder="e.g., ABCDE1234F">
              </div>
              <div>
                <label for="kyc-purpose" class="form-label small fw-semibold">Collection Purpose</label>
                <input type="text" id="kyc-purpose" name="purpose" class="form-control form-control-sm" required value="Booking and property registry verification">
              </div>
              <div>
                <label for="kyc-file" class="form-label small fw-semibold">Upload Document (PDF/JPG/PNG)</label>
                <input type="file" id="kyc-file" name="document" class="form-control form-control-sm" accept=".pdf,.jpg,.jpeg,.png">
              </div>
              <div class="form-check small">
                <input class="form-check-input" type="checkbox" id="kyc-consent" name="consentAccepted" value="1" required>
                <label class="form-check-label" for="kyc-consent">
                  I explicitly consent to AES-256 encrypted KYC storage strictly for verified transaction compliance. Documents are never exposed to ordinary brokers.
                </label>
              </div>
              <button type="submit" class="btn btn-navy btn-sm fw-semibold">Encrypt &amp; Upload KYC</button>
            </form>
          </div>
        </div>
      </div>

      <div class="col-lg-7">
        <div class="card border-0 shadow-sm">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Submitted KYC Records</h2></div>
          <div class="card-body">
            <?php if (empty($kycDocs)): ?>
              <p class="small text-muted mb-0">No KYC documents uploaded yet.</p>
            <?php else: ?>
              <div class="table-responsive">
                <table class="table table-sm align-middle mb-0">
                  <thead><tr><th scope="col">Document</th><th scope="col">Masked No.</th><th scope="col">Retention Until</th><th scope="col">Status</th></tr></thead>
                  <tbody>
                    <?php foreach ($kycDocs as $k): ?>
                      <tr>
                        <td class="small fw-semibold"><?= e(ucwords(str_replace('_', ' ', (string)$k['document_type']))) ?></td>
                        <td><code><?= e($k['document_number_masked'] ?? '****') ?></code></td>
                        <td class="small"><?= e(date('d M Y', strtotime((string)$k['retention_until']))) ?></td>
                        <td><span class="badge bg-navy"><?= e(strtoupper((string)$k['verification_status'])) ?></span></td>
                      </tr>
                    <?php endforeach; ?>
                  </tbody>
                </table>
              </div>
            <?php endif; ?>
          </div>
        </div>
      </div>
    </div>

  <?php elseif ($tab === 'notifications'): ?>
    <div class="card border-0 shadow-sm">
      <div class="card-header bg-white py-3 d-flex justify-content-between align-items-center">
        <h2 class="h6 fw-bold text-navy mb-0">Notifications &amp; Price Alerts</h2>
        <form method="POST" action="/dashboard.php?tab=notifications">
          <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
          <input type="hidden" name="action" value="mark_all_read">
          <button type="submit" class="btn btn-sm btn-outline-secondary">Mark All Read</button>
        </form>
      </div>
      <div class="card-body">
        <?php if (empty($notifications)): ?>
          <p class="small text-muted mb-0">No notifications yet.</p>
        <?php else: ?>
          <?php foreach ($notifications as $n): ?>
            <div class="border-bottom pb-2 mb-2">
              <div class="d-flex justify-content-between">
                <strong class="small text-navy"><?= e($n['title']) ?></strong>
                <span class="small text-muted"><?= e(date('d M Y H:i', strtotime((string)$n['created_at']))) ?></span>
              </div>
              <div class="small text-secondary"><?= e($n['body']) ?></div>
            </div>
          <?php endforeach; ?>
        <?php endif; ?>
      </div>
    </div>

  <?php elseif ($tab === 'profile'): ?>
    <div class="row g-4">
      <div class="col-lg-6">
        <div class="card border-0 shadow-sm">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Profile Information</h2></div>
          <div class="card-body">
            <form method="POST" action="/dashboard.php?tab=profile" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="action" value="update_profile">
              <div><label for="prof-name" class="form-label small fw-semibold">Full Name</label><input id="prof-name" name="fullName" class="form-control form-control-sm" required value="<?= e($me['full_name'] ?? '') ?>"></div>
              <div><label for="prof-addr" class="form-label small fw-semibold">Address</label><textarea id="prof-addr" name="addressLine" class="form-control form-control-sm" rows="2"><?= e($me['address_line'] ?? '') ?></textarea></div>
              <div class="row g-2">
                <div class="col-4"><label for="prof-city" class="form-label small fw-semibold">City</label><input id="prof-city" name="city" class="form-control form-control-sm" value="<?= e($me['city'] ?? '') ?>"></div>
                <div class="col-4"><label for="prof-state" class="form-label small fw-semibold">State</label><input id="prof-state" name="state" class="form-control form-control-sm" value="<?= e($me['state'] ?? '') ?>"></div>
                <div class="col-4"><label for="prof-pin" class="form-label small fw-semibold">PIN</label><input id="prof-pin" name="pinCode" class="form-control form-control-sm" value="<?= e($me['pin_code'] ?? '') ?>"></div>
              </div>
              <button type="submit" class="btn btn-navy btn-sm fw-semibold">Save Profile</button>
            </form>
          </div>
        </div>
      </div>
      <div class="col-lg-6">
        <div class="card border-0 shadow-sm">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Change Password</h2></div>
          <div class="card-body">
            <form method="POST" action="/dashboard.php?tab=profile" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="action" value="change_password">
              <div><label for="cp-curr" class="form-label small fw-semibold">Current Password</label><input type="password" id="cp-curr" name="currentPassword" class="form-control form-control-sm" required></div>
              <div><label for="cp-new" class="form-label small fw-semibold">New Password (Min 8 chars)</label><input type="password" id="cp-new" name="newPassword" class="form-control form-control-sm" minlength="8" required></div>
              <button type="submit" class="btn btn-gold btn-sm fw-semibold">Update Password</button>
            </form>
          </div>
        </div>
      </div>
    </div>

  <?php else: ?>
    <div class="row g-4">
      <div class="col-lg-5">
        <div class="card border-0 shadow-sm">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">Open Support Ticket</h2></div>
          <div class="card-body">
            <form method="POST" action="/dashboard.php?tab=support" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="action" value="create_ticket">
              <div><label for="t-subj" class="form-label small fw-semibold">Subject</label><input id="t-subj" name="subject" class="form-control form-control-sm" required></div>
              <div><label for="t-desc" class="form-label small fw-semibold">Description</label><textarea id="t-desc" name="description" class="form-control form-control-sm" rows="3" required></textarea></div>
              <button type="submit" class="btn btn-navy btn-sm fw-semibold">Submit Ticket</button>
            </form>
          </div>
        </div>
      </div>
      <div class="col-lg-7">
        <div class="card border-0 shadow-sm">
          <div class="card-header bg-white py-3"><h2 class="h6 fw-bold text-navy mb-0">My Support Tickets</h2></div>
          <div class="card-body">
            <?php if (empty($tickets)): ?>
              <p class="small text-muted mb-0">No support tickets submitted.</p>
            <?php else: ?>
              <?php foreach ($tickets as $t): ?>
                <div class="border-bottom pb-2 mb-2 small">
                  <strong class="text-navy"><?= e($t['ticket_code']) ?></strong> &bull; <?= e($t['subject']) ?>
                  <div>Status: <span class="badge bg-secondary"><?= e($t['status']) ?></span></div>
                </div>
              <?php endforeach; ?>
            <?php endif; ?>
          </div>
        </div>
      </div>
    </div>
  <?php endif; ?>
</div>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
