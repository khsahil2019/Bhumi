  </main>

  <!-- Floating Compare Tray (Persisted across pages) -->
  <div id="pn-compare-dock" class="pn-compare-dock d-none" role="region" aria-label="Property comparison tray">
    <div class="d-flex flex-wrap justify-content-between align-items-center gap-2">
      <div class="small">
        <span class="badge bg-gold text-navy me-2">COMPARE</span>
        <span id="pn-compare-dock-list" class="fw-semibold"></span>
      </div>
      <div class="d-flex gap-2">
        <button type="button" id="pn-compare-dock-clear" class="btn btn-sm btn-outline-light">Clear</button>
        <a id="pn-compare-dock-go" href="/compare.php" class="btn btn-sm btn-gold fw-semibold">Compare Now &rarr;</a>
      </div>
    </div>
  </div>

  <footer class="pn-footer mt-5 pt-5 pb-4 text-white">
    <div class="container">
      <div class="row g-4 pb-4 border-bottom border-secondary-subtle">
        <div class="col-lg-4">
          <div class="d-flex align-items-center gap-2 mb-3">
            <span class="pn-crest" aria-hidden="true">PN</span>
            <span class="h5 fw-bold mb-0 text-white">PROPERTY NETWORK</span>
          </div>
          <p class="small text-white-50 mb-3">
            A centrally managed, privacy-first real estate marketplace connecting verified buyers, property owners, and authorized RERA brokers with transparent deal tracking.
          </p>
          <span class="badge bg-gold text-navy fw-semibold">Zero Owner Spam • Encrypted KYC</span>
        </div>

        <div class="col-6 col-lg-2">
          <h2 class="h6 fw-bold text-gold mb-3">Discover</h2>
          <ul class="list-unstyled small d-grid gap-2">
            <li><a href="/properties.php?category=residential_plot" class="footer-link">Residential Plots</a></li>
            <li><a href="/properties.php?category=flat_apartment" class="footer-link">Flats &amp; Apartments</a></li>
            <li><a href="/properties.php?category=independent_house" class="footer-link">Independent Houses</a></li>
            <li><a href="/properties.php?category=commercial" class="footer-link">Commercial Spaces</a></li>
          </ul>
        </div>

        <div class="col-6 col-lg-3">
          <h2 class="h6 fw-bold text-gold mb-3">Buyer Services</h2>
          <ul class="list-unstyled small d-grid gap-2">
            <li><a href="/auth.php?mode=register" class="footer-link">Mobile OTP Registration</a></li>
            <li><a href="/dashboard.php?tab=enquiries" class="footer-link">Track Enquiries &amp; Visits</a></li>
            <li><a href="/compare.php" class="footer-link">Compare Properties</a></li>
            <li><a href="/dashboard.php?tab=kyc" class="footer-link">Encrypted Buyer KYC</a></li>
          </ul>
        </div>

        <div class="col-lg-3">
          <h2 class="h6 fw-bold text-gold mb-3">Platform Portals</h2>
          <ul class="list-unstyled small d-grid gap-2">
            <li><a href="<?= e(PN_ADMIN_URL) ?>" class="footer-link" target="_blank" rel="noopener">Super Admin Dashboard</a></li>
            <li><a href="/index.php#how-it-works" class="footer-link">How Property Network Works</a></li>
            <li><a href="/index.php#faq" class="footer-link">Buyer Privacy &amp; FAQ</a></li>
          </ul>
        </div>
      </div>

      <div class="d-flex flex-wrap justify-content-between align-items-center pt-3 small text-white-50">
        <p class="mb-0">&copy; <?= date('Y') ?> Property Network. All property transactions verified centrally.</p>
        <p class="mb-0">Built with HTML5, CSS3, Bootstrap 5 &amp; PHP</p>
      </div>
    </div>
  </footer>

  <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
  <script src="/assets/js/main.js"></script>
</body>
</html>
