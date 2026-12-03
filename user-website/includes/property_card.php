<?php
declare(strict_types=1);

/**
 * Renders a privacy-safe public property card with quick Compare toggle.
 */
function render_property_card(array $prop): void
{
    $images = $prop['images'] ?? [];
    $imgUrl = !empty($images[0]['image_url'])
        ? $images[0]['image_url']
        : 'https://images.unsplash.com/photo-1600585154340-be6161a56a0c?w=900';
    $areaText = !empty($prop['built_up_area_sqft'])
        ? number_format((float)$prop['built_up_area_sqft']) . ' sq.ft Built-up'
        : (!empty($prop['plot_size_sqft']) ? number_format((float)$prop['plot_size_sqft']) . ' sq.ft Plot' : 'Verified Dimensions');
    $facing = $prop['facing_direction'] ?? null;
    ?>
    <article class="pn-property-card h-100 d-flex flex-column overflow-hidden">
      <div class="pn-prop-img-wrap">
        <a href="/property.php?id=<?= urlencode((string)$prop['id']) ?>" class="d-block w-100 h-100">
          <img
            src="<?= e($imgUrl) ?>"
            alt="<?= e($prop['title'] ?? 'Property image') ?>"
            width="640"
            height="400"
            loading="lazy"
          >
        </a>
        <div class="pn-prop-overlay"></div>
        <div class="position-absolute top-0 start-0 p-2 d-flex gap-1 flex-wrap">
          <?php if (!empty($prop['is_featured'])): ?>
            <span class="badge bg-gold text-navy fw-bold"><i class="bi bi-star-fill me-1" aria-hidden="true"></i>Featured</span>
          <?php endif; ?>
          <span class="badge bg-navy text-white"><?= e(category_label((string)($prop['category'] ?? ''))) ?></span>
        </div>
        <div class="position-absolute bottom-0 start-0 end-0 p-2 d-flex justify-content-between align-items-center">
          <span class="badge text-bg-light border fw-semibold"><?= e($prop['property_code'] ?? '') ?></span>
          <?php if ($facing): ?>
            <span class="badge bg-dark bg-opacity-75 text-white"><i class="bi bi-compass me-1" aria-hidden="true"></i><?= e($facing) ?></span>
          <?php endif; ?>
        </div>
      </div>

      <div class="p-3 d-flex flex-column flex-grow-1">
        <div class="d-flex justify-content-between align-items-baseline gap-2 mb-1">
          <span class="pn-price-tag"><?= e(format_inr($prop['asking_price'] ?? 0)) ?></span>
          <span class="badge <?= !empty($prop['is_negotiable']) ? 'text-bg-success-subtle text-success-emphasis' : 'text-bg-secondary-subtle text-secondary-emphasis' ?>">
            <i class="bi <?= !empty($prop['is_negotiable']) ? 'bi-check-circle' : 'bi-lock' ?> me-1" aria-hidden="true"></i>
            <?= !empty($prop['is_negotiable']) ? 'Negotiable' : 'Fixed Price' ?>
          </span>
        </div>

        <h3 class="h6 fw-bold text-navy mb-1">
          <a href="/property.php?id=<?= urlencode((string)$prop['id']) ?>" class="text-decoration-none text-navy">
            <?= e($prop['title'] ?? '') ?>
          </a>
        </h3>

        <p class="small text-muted mb-3">
          <i class="bi bi-geo-alt-fill text-gold me-1" aria-hidden="true"></i>
          <?= e(($prop['locality'] ?? '') . ', ' . ($prop['city'] ?? '') . ', ' . ($prop['state'] ?? '')) ?>
        </p>

        <div class="mt-auto pt-2 border-top d-flex flex-wrap justify-content-between align-items-center gap-2 small text-secondary">
          <span><i class="bi bi-aspect-ratio me-1" aria-hidden="true"></i><?= e($areaText) ?></span>
          <div class="d-flex gap-1">
            <button
              type="button"
              class="btn btn-sm btn-outline-secondary py-0 px-2 btn-compare-toggle"
              data-prop-id="<?= e((string)$prop['id']) ?>"
              data-prop-code="<?= e((string)($prop['property_code'] ?? '')) ?>"
              aria-pressed="false"
            >
              <i class="bi bi-columns-gap me-1" aria-hidden="true"></i>Compare
            </button>
            <a href="/property.php?id=<?= urlencode((string)$prop['id']) ?>" class="btn btn-sm btn-navy py-0 px-2 fw-semibold">
              Explore
            </a>
          </div>
        </div>
      </div>
    </article>
    <?php
}
