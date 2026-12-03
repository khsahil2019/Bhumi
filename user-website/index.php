<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/header.php';
require_once __DIR__ . '/includes/property_card.php';

$pageTitle = 'Property Network | Introduction & Verified Real Estate Marketplace';
$activePage = 'home';

$homeRes = pn_api_request('GET', '/properties/home');
$homeData = $homeRes['ok'] && is_array($homeRes['data']) ? $homeRes['data'] : [];
$featured = $homeData['featured'] ?? [];
$latest = $homeData['latest'] ?? [];
$locations = $homeData['popularLocations'] ?? [];
$recentlyViewed = $homeData['recentlyViewed'] ?? [];

$spotlight = $featured[0] ?? ($latest[0] ?? null);
$activeTotal = count($latest);
$citiesTotal = count($locations);
?>

<!-- 1. FULL INTRODUCTORY HERO SECTION -->
<section class="pn-hero py-5">
  <div class="container py-lg-4">
    <div class="row align-items-center g-4 g-lg-5">
      <div class="col-lg-7">
        <div class="pn-hero-badge mb-3">
          <i class="bi bi-shield-check" aria-hidden="true"></i>
          <span>Centrally Verified Real Estate &amp; Privacy-First Marketplace</span>
        </div>
        <h1 class="pn-hero-title font-display fw-bold mb-3">
          Verified Properties. Protected Privacy. Transparent Deals.
        </h1>
        <p class="lead text-white-50 mb-4">
          Welcome to <strong class="text-white">Property Network</strong> &mdash; explore approved plots, apartments, villas, and commercial spaces with protected owner privacy, dedicated broker guidance, and audited transactions.
        </p>

        <!-- Quick Hero Search Bar -->
        <search class="pn-search-bar mb-3">
          <form action="/properties.php" method="GET" class="row g-2 align-items-center">
            <div class="col-md-5">
              <label for="hero-q" class="visually-hidden">Search city, locality, or PIN code</label>
              <input
                type="search"
                id="hero-q"
                name="q"
                class="form-control"
                placeholder="City, locality, PIN code or ID..."
              >
            </div>
            <div class="col-md-4">
              <label for="hero-cat" class="visually-hidden">Property Category</label>
              <select id="hero-cat" name="category" class="form-select">
                <option value="">All Categories</option>
                <option value="residential_plot">Residential Plots</option>
                <option value="flat_apartment">Flats &amp; Apartments</option>
                <option value="independent_house">Independent Houses</option>
                <option value="commercial">Commercial Properties</option>
              </select>
            </div>
            <div class="col-md-3 d-grid">
              <button type="submit" class="btn btn-navy fw-semibold">
                <i class="bi bi-search me-1" aria-hidden="true"></i>Explore
              </button>
            </div>
          </form>
        </search>

        <!-- Quick Budget Jump Pills -->
        <div class="d-flex flex-wrap align-items-center gap-2 mb-4 small">
          <span class="text-white-50">Quick Explore:</span>
          <a href="/properties.php?maxBudget=10000000" class="badge rounded-pill text-bg-light text-navy text-decoration-none px-3 py-2">Under ₹1 Cr</a>
          <a href="/properties.php?minBudget=10000000&maxBudget=30000000" class="badge rounded-pill text-bg-light text-navy text-decoration-none px-3 py-2">₹1 Cr &ndash; ₹3 Cr</a>
          <a href="/properties.php?isNegotiable=true" class="badge rounded-pill text-bg-light text-navy text-decoration-none px-3 py-2">Negotiable Only</a>
          <a href="/properties.php?sort=featured" class="badge rounded-pill bg-gold text-navy text-decoration-none px-3 py-2 fw-bold">Featured Picks</a>
        </div>

        <!-- Live Platform Metrics Strip -->
        <div class="row g-2">
          <div class="col-6 col-sm-4">
            <div class="pn-stat-pill">
              <div class="h5 fw-bold text-gold mb-0"><?= (int)$activeTotal ?>+</div>
              <div class="small text-white-50">Verified Listings</div>
            </div>
          </div>
          <div class="col-6 col-sm-4">
            <div class="pn-stat-pill">
              <div class="h5 fw-bold text-gold mb-0"><?= max(1, (int)$citiesTotal) ?> Cities</div>
              <div class="small text-white-50">Prime Locations</div>
            </div>
          </div>
          <div class="col-12 col-sm-4">
            <div class="pn-stat-pill">
              <div class="h5 fw-bold text-gold mb-0">100%</div>
              <div class="small text-white-50">Owner Privacy Guard</div>
            </div>
          </div>
        </div>
      </div>

      <div class="col-lg-5">
        <div class="pn-hero-card shadow-lg">
          <div class="position-relative">
            <img
              src="<?= e($spotlight['images'][0]['image_url'] ?? 'https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?w=1000') ?>"
              alt="<?= e($spotlight['title'] ?? 'Luxury verified residence showcased on Property Network') ?>"
              class="w-100"
              style="height: 255px; object-fit: cover;"
              fetchpriority="high"
              width="600"
              height="340"
            >
            <span class="badge bg-gold text-navy fw-bold position-absolute top-0 start-0 m-3">
              <i class="bi bi-stars me-1" aria-hidden="true"></i>SPOTLIGHT PROPERTY
            </span>
          </div>
          <div class="p-4">
            <div class="d-flex justify-content-between align-items-center mb-2">
              <span class="badge bg-navy text-white"><?= e($spotlight['property_code'] ?? 'VERIFIED') ?></span>
              <?php if ($spotlight): ?>
                <span class="h5 fw-bold text-navy mb-0"><?= e(format_inr($spotlight['asking_price'])) ?></span>
              <?php endif; ?>
            </div>
            <h2 class="h5 fw-bold text-navy mb-1">
              <?= e($spotlight['title'] ?? 'Admin-Approved Verified Listings') ?>
            </h2>
            <p class="small text-muted mb-3">
              <i class="bi bi-geo-alt-fill text-gold me-1" aria-hidden="true"></i>
              <?= e($spotlight ? ($spotlight['approximate_location'] . ' • ' . $spotlight['city']) : 'Every property passes document verification before appearing to buyers.') ?>
            </p>
            <div class="d-flex justify-content-between align-items-center border-top pt-3 small">
              <span><i class="bi bi-shield-lock-fill text-gold me-1" aria-hidden="true"></i>Owner PII Protected</span>
              <?php if ($spotlight): ?>
                <a href="/property.php?id=<?= urlencode((string)$spotlight['id']) ?>" class="btn btn-sm btn-navy fw-semibold">
                  View Details &rarr;
                </a>
              <?php endif; ?>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>

<!-- 2. INTERACTIVE PLATFORM INTRODUCTION TABS -->
<section class="py-5 bg-white border-bottom">
  <div class="container">
    <div class="text-center mx-auto mb-4" style="max-width: 740px;">
      <span class="badge bg-gold text-navy mb-2">COMPLETE PLATFORM INTRODUCTION</span>
      <h2 class="h2 font-display fw-bold text-navy">Everything You Need in One Trusted Real Estate Network</h2>
      <p class="text-muted">Switch perspectives below to see how Property Network protects buyers, governs brokers, and audits every deal.</p>
    </div>

    <ul class="nav nav-pills justify-content-center gap-2 mb-4 pn-eco-tabs" id="ecoTabs" role="tablist">
      <li class="nav-item" role="presentation">
        <button class="nav-link active" id="tab-buyers-btn" data-bs-toggle="pill" data-bs-target="#tab-buyers" type="button" role="tab" aria-controls="tab-buyers" aria-selected="true">
          <i class="bi bi-house-check me-1" aria-hidden="true"></i>For Property Buyers
        </button>
      </li>
      <li class="nav-item" role="presentation">
        <button class="nav-link" id="tab-privacy-btn" data-bs-toggle="pill" data-bs-target="#tab-privacy" type="button" role="tab" aria-controls="tab-privacy" aria-selected="false">
          <i class="bi bi-shield-lock me-1" aria-hidden="true"></i>Privacy &amp; Encrypted KYC
        </button>
      </li>
      <li class="nav-item" role="presentation">
        <button class="nav-link" id="tab-network-btn" data-bs-toggle="pill" data-bs-target="#tab-network" type="button" role="tab" aria-controls="tab-network" aria-selected="false">
          <i class="bi bi-diagram-3 me-1" aria-hidden="true"></i>Verified Broker Ecosystem
        </button>
      </li>
    </ul>

    <div class="tab-content">
      <div class="tab-pane fade show active" id="tab-buyers" role="tabpanel" aria-labelledby="tab-buyers-btn">
        <div class="row g-3">
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-funnel" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Precision Search &amp; Filters</h3><p class="small text-muted mb-0">Filter by state, city, locality, PIN code, budget, plot size, built-up area, facing, and readiness.</p></div></div>
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-columns-gap" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Wishlist &amp; Side-by-Side Compare</h3><p class="small text-muted mb-0">Save favorites, compare up to 4 properties side-by-side from anywhere, and get instant price-change alerts.</p></div></div>
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-calendar2-check" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Tracked Site Visits &amp; Leads</h3><p class="small text-muted mb-0">Every enquiry creates a unique Lead ID assigned to an authorized broker with real-time status updates.</p></div></div>
        </div>
      </div>

      <div class="tab-pane fade" id="tab-privacy" role="tabpanel" aria-labelledby="tab-privacy-btn">
        <div class="row g-3">
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-eye-slash" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Zero Owner PII Exposure</h3><p class="small text-muted mb-0">Owner name, phone, email, exact plot numbers, and internal broker base prices are never exposed on buyer screens or APIs.</p></div></div>
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-file-earmark-lock2" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">AES-256 Encrypted KYC Vault</h3><p class="small text-muted mb-0">KYC is collected only when needed at transaction stages with explicit user consent and retention policies.</p></div></div>
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-person-x" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Restricted Compliance Access</h3><p class="small text-muted mb-0">Ordinary brokers cannot view or download buyer KYC documents; only authorized compliance admins can review them.</p></div></div>
        </div>
      </div>

      <div class="tab-pane fade" id="tab-network" role="tabpanel" aria-labelledby="tab-network-btn">
        <div class="row g-3">
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-patch-check" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Admin-Approved Onboarding</h3><p class="small text-muted mb-0">Brokers cannot self-activate. All accounts, property assignments, and commission slabs are centrally governed.</p></div></div>
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-award" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Verified Evidence Closure</h3><p class="small text-muted mb-0">Deals progress through 11 audited stages from enquiry to token confirmation and registry verification.</p></div></div>
          <div class="col-md-4"><div class="pn-feature-card p-4 h-100"><div class="pn-step-num mb-3"><i class="bi bi-graph-up-arrow" aria-hidden="true"></i></div><h3 class="h6 fw-bold text-navy">Compliant 3-Level Rewards</h3><p class="small text-muted mb-0">Referral incentives apply strictly to verified property sales&mdash;never recruitment&mdash;with full ledger transparency.</p></div></div>
        </div>
      </div>
    </div>
  </div>
</section>

<!-- 3. HOW IT WORKS (4-STEP WALKTHROUGH) -->
<section id="how-it-works" class="py-5">
  <div class="container">
    <div class="d-flex flex-wrap justify-content-between align-items-end mb-4 gap-2">
      <div>
        <span class="badge bg-navy text-gold mb-2">STEP-BY-STEP JOURNEY</span>
        <h2 class="h2 font-display fw-bold text-navy mb-0">How Property Network Works for Buyers</h2>
      </div>
      <a href="/auth.php?mode=register" class="btn btn-navy btn-sm fw-semibold">Start Free Registration</a>
    </div>

    <div class="row g-3">
      <div class="col-md-6 col-lg-3">
        <div class="pn-step-card p-4 h-100">
          <div class="pn-step-num mb-3">01</div>
          <h3 class="h6 fw-bold text-navy">Register with Mobile OTP</h3>
          <p class="small text-muted mb-0">Verify your mobile number in seconds to unlock wishlist price alerts, saved comparisons, and enquiry tracking.</p>
        </div>
      </div>
      <div class="col-md-6 col-lg-3">
        <div class="pn-step-card p-4 h-100">
          <div class="pn-step-num mb-3">02</div>
          <h3 class="h6 fw-bold text-navy">Filter &amp; Compare</h3>
          <p class="small text-muted mb-0">Filter by city, PIN, budget, facing direction, and area&mdash;then compare up to 4 shortlisted properties side-by-side.</p>
        </div>
      </div>
      <div class="col-md-6 col-lg-3">
        <div class="pn-step-card p-4 h-100">
          <div class="pn-step-num mb-3">03</div>
          <h3 class="h6 fw-bold text-navy">Enquire &amp; Visit Site</h3>
          <p class="small text-muted mb-0">Request a callback or schedule a site visit. Receive a unique Lead ID and follow every broker update live.</p>
        </div>
      </div>
      <div class="col-md-6 col-lg-3">
        <div class="pn-step-card p-4 h-100">
          <div class="pn-step-num mb-3">04</div>
          <h3 class="h6 fw-bold text-navy">Verified Booking &amp; Registry</h3>
          <p class="small text-muted mb-0">Upload encrypted KYC only at booking stage. Token payments, agreements, and registry are centrally verified.</p>
        </div>
      </div>
    </div>
  </div>
</section>

<!-- 4. FEATURED & LATEST VERIFIED PROPERTIES -->
<section class="py-5 bg-white border-top border-bottom">
  <div class="container">
    <div class="d-flex flex-wrap justify-content-between align-items-center mb-4 gap-2">
      <div>
        <span class="badge bg-gold text-navy mb-1">LIVE VERIFIED INVENTORY</span>
        <h2 class="h2 font-display fw-bold text-navy mb-0">Featured Properties</h2>
      </div>
      <a href="/properties.php?sort=featured" class="btn btn-navy btn-sm fw-semibold">Explore Full Catalog &rarr;</a>
    </div>

    <?php if (empty($featured) && empty($latest)): ?>
      <div class="alert alert-info">
        Live property feed will appear here when the backend API server (<code><?= e(PN_API_BASE) ?></code>) is running.
      </div>
    <?php else: ?>
      <div class="row g-4 mb-5">
        <?php foreach (array_slice($featured ?: $latest, 0, 3) as $prop): ?>
          <div class="col-md-6 col-lg-4">
            <?php render_property_card($prop); ?>
          </div>
        <?php endforeach; ?>
      </div>

      <?php if (!empty($latest)): ?>
        <div class="d-flex justify-content-between align-items-center mb-3">
          <h2 class="h4 font-display fw-bold text-navy mb-0">Latest Approved Listings</h2>
          <a href="/properties.php?sort=latest" class="small fw-semibold text-navy text-decoration-none">See All Latest &rarr;</a>
        </div>
        <div class="row g-4">
          <?php foreach (array_slice($latest, 0, 4) as $prop): ?>
            <div class="col-md-6 col-lg-3">
              <?php render_property_card($prop); ?>
            </div>
          <?php endforeach; ?>
        </div>
      <?php endif; ?>

      <?php if (!empty($recentlyViewed)): ?>
        <div class="mt-5">
          <h2 class="h4 font-display fw-bold text-navy mb-3">Your Recently Viewed Properties</h2>
          <div class="row g-4">
            <?php foreach (array_slice($recentlyViewed, 0, 3) as $prop): ?>
              <div class="col-md-6 col-lg-4">
                <?php render_property_card($prop); ?>
              </div>
            <?php endforeach; ?>
          </div>
        </div>
      <?php endif; ?>
    <?php endif; ?>
  </div>
</section>

<!-- 5. INTERACTIVE BUDGET & EMI EXPLORER + CATEGORIES -->
<section class="py-5">
  <div class="container">
    <div class="row g-4 align-items-stretch">
      <div class="col-lg-6">
        <div class="card border-0 shadow-sm h-100 rounded-4">
          <div class="card-body p-4">
            <span class="badge bg-gold text-navy mb-2">INTERACTIVE PLANNER</span>
            <h2 class="h4 font-display fw-bold text-navy mb-2">Budget &amp; Monthly EMI Estimator</h2>
            <p class="small text-muted mb-4">Slide to estimate monthly home-loan payments and jump straight to properties within your budget.</p>

            <div class="d-grid gap-3">
              <div>
                <div class="d-flex justify-content-between small fw-semibold">
                  <label for="emi-price">Target Property Budget</label>
                  <span id="emi-price-label" class="text-navy fw-bold">₹1.00 Cr</span>
                </div>
                <input type="range" id="emi-price" class="form-range" min="3000000" max="60000000" step="500000" value="15000000">
              </div>

              <div class="row g-3">
                <div class="col-sm-4">
                  <div class="d-flex justify-content-between small fw-semibold">
                    <label for="emi-down">Down Pay</label>
                    <span id="emi-down-label">20%</span>
                  </div>
                  <input type="range" id="emi-down" class="form-range" min="10" max="60" step="5" value="20">
                </div>
                <div class="col-sm-4">
                  <div class="d-flex justify-content-between small fw-semibold">
                    <label for="emi-rate">Rate p.a.</label>
                    <span id="emi-rate-label">8.5%</span>
                  </div>
                  <input type="range" id="emi-rate" class="form-range" min="6.5" max="12" step="0.5" value="8.5">
                </div>
                <div class="col-sm-4">
                  <div class="d-flex justify-content-between small fw-semibold">
                    <label for="emi-years">Tenure</label>
                    <span id="emi-years-label">20 yrs</span>
                  </div>
                  <input type="range" id="emi-years" class="form-range" min="5" max="30" step="1" value="20">
                </div>
              </div>

              <div class="p-3 bg-navy text-white rounded-3 d-flex flex-wrap justify-content-between align-items-center gap-3 mt-2">
                <div>
                  <div class="small text-white-50">Estimated Monthly EMI</div>
                  <div id="emi-monthly-out" class="h4 fw-bold text-gold mb-0">₹0/mo</div>
                  <div class="small text-white-50">Loan Amount: <span id="emi-loan-out" class="text-white fw-semibold">₹0</span></div>
                </div>
                <a id="emi-search-link" href="/properties.php?maxBudget=15000000" class="btn btn-gold fw-semibold btn-sm">
                  Find Matching Properties &rarr;
                </a>
              </div>
            </div>
          </div>
        </div>
      </div>

      <div class="col-lg-6">
        <div class="row g-3 h-100">
          <?php
          $cats = [
            ['residential_plot', 'Residential Plots', 'bi-grid-3x3-gap', 'Approved gated layouts, corner plots & clear titles.'],
            ['flat_apartment', 'Flats & Apartments', 'bi-building', 'Ready-to-move and premium high-rise homes.'],
            ['independent_house', 'Independent Houses', 'bi-house-heart', 'Bespoke villas and standalone residences.'],
            ['commercial', 'Commercial Spaces', 'bi-briefcase', 'Grade-A corporate floors and retail investments.'],
          ];
          foreach ($cats as [$slug, $title, $icon, $desc]): ?>
            <div class="col-sm-6">
              <a href="/properties.php?category=<?= e($slug) ?>" class="text-decoration-none">
                <div class="pn-category-card p-4 h-100 d-flex flex-column justify-content-between">
                  <div>
                    <div class="pn-step-num mb-3"><i class="bi <?= e($icon) ?>" aria-hidden="true"></i></div>
                    <h3 class="h6 fw-bold text-navy mb-1"><?= e($title) ?></h3>
                    <p class="small text-muted mb-2"><?= e($desc) ?></p>
                  </div>
                  <span class="small fw-semibold text-navy">Browse Listings &rarr;</span>
                </div>
              </a>
            </div>
          <?php endforeach; ?>
        </div>
      </div>
    </div>
  </div>
</section>

<!-- 6. PRIVACY GUARANTEE & POPULAR LOCATIONS -->
<section id="privacy-guarantee" class="py-5 bg-navy text-white">
  <div class="container">
    <div class="row g-4 align-items-center">
      <div class="col-lg-6">
        <span class="badge bg-gold text-navy mb-2">TRUST &amp; GOVERNANCE</span>
        <h2 class="h2 font-display fw-bold mb-3">Built-In Buyer Privacy &amp; Regulated Broker Accountability</h2>
        <p class="text-white-50">
          Every property on Property Network passes strict verification before going live, backed by database-enforced privacy:
        </p>
        <ul class="list-unstyled d-grid gap-2 small">
          <li><i class="bi bi-check-circle-fill text-gold me-2" aria-hidden="true"></i>Owner name, phone, email, and exact plot numbers are never exposed publicly.</li>
          <li><i class="bi bi-check-circle-fill text-gold me-2" aria-hidden="true"></i>Internal broker base prices &amp; commission slabs stay hidden from buyers.</li>
          <li><i class="bi bi-check-circle-fill text-gold me-2" aria-hidden="true"></i>Broker incentives &amp; 3-level referral rewards apply solely to verified completed property transactions.</li>
          <li><i class="bi bi-check-circle-fill text-gold me-2" aria-hidden="true"></i>No deal is marked closed on a broker claim alone; admin evidence verification is mandatory.</li>
        </ul>
      </div>

      <div class="col-lg-6">
        <div class="bg-white text-dark rounded-4 p-4 shadow">
          <h3 class="h5 fw-bold text-navy mb-3">Popular Cities on Property Network</h3>
          <?php if (!empty($locations)): ?>
            <div class="d-flex flex-wrap gap-2 mb-4">
              <?php foreach ($locations as $loc): ?>
                <a
                  href="/properties.php?city=<?= urlencode((string)$loc['city']) ?>"
                  class="btn btn-outline-secondary btn-sm rounded-pill"
                >
                  <i class="bi bi-geo-alt-fill text-gold me-1" aria-hidden="true"></i>
                  <?= e($loc['city']) ?>, <?= e($loc['state']) ?>
                  <span class="badge bg-navy text-white ms-1"><?= (int)$loc['property_count'] ?></span>
                </a>
              <?php endforeach; ?>
            </div>
          <?php else: ?>
            <p class="small text-muted">Bengaluru, Hyderabad, Mumbai, Pune and expanding nationwide.</p>
          <?php endif; ?>

          <div class="border-top pt-3 d-flex flex-wrap justify-content-between align-items-center gap-2">
            <div>
              <div class="fw-bold text-navy">Ready to shortlist your next property?</div>
              <div class="small text-muted">Save favorites, compare specs, and schedule a verified visit.</div>
            </div>
            <a href="/properties.php" class="btn btn-gold fw-semibold">Open Search Catalog</a>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>

<!-- 7. FAQ ACCORDION -->
<section id="faq" class="py-5">
  <div class="container" style="max-width: 860px;">
    <div class="text-center mb-4">
      <h2 class="h3 font-display fw-bold text-navy">Frequently Asked Questions</h2>
      <p class="text-muted small">Everything new buyers ask before submitting an enquiry.</p>
    </div>
    <div class="pn-faq">
      <details name="faq" open>
        <summary>Why are owner contact details and exact plot numbers hidden on public listings?</summary>
        <p class="small text-muted mt-2 mb-0">
          Property Network protects property owners from unsolicited spam and protects buyers from unverified transactions. All site visits and negotiations happen through centrally verified brokers and audited deal stages.
        </p>
      </details>
      <details name="faq">
        <summary>When do I need to submit Buyer KYC documents?</summary>
        <p class="small text-muted mt-2 mb-0">
          You can browse, search, shortlist, compare, and schedule site visits without uploading KYC. Encrypted KYC (PAN, Identity, Address, or Financial Eligibility) is requested only when advancing to sensitive booking and agreement stages, and is never visible to ordinary brokers.
        </p>
      </details>
      <details name="faq">
        <summary>How do price change alerts work on my wishlist?</summary>
        <p class="small text-muted mt-2 mb-0">
          Whenever an admin approves an updated display price for a property saved in your wishlist, you automatically receive a notification in your Buyer Account dashboard.
        </p>
      </details>
    </div>
  </div>
</section>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
