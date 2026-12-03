<?php
declare(strict_types=1);
require_once __DIR__ . '/includes/api.php';

$action = $_GET['action'] ?? '';
$mode = $_GET['mode'] ?? 'login';
$redirect = (string)($_GET['redirect'] ?? '/dashboard.php');
if (!str_starts_with($redirect, '/')) {
    $redirect = '/dashboard.php';
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && $action === 'logout') {
    if (pn_verify_csrf($_POST['csrf_token'] ?? null)) {
        if (!empty($_SESSION['pn_token'])) {
            pn_api_request('POST', '/auth/logout', ['refreshToken' => $_SESSION['pn_refresh'] ?? null]);
        }
        unset($_SESSION['pn_token'], $_SESSION['pn_refresh'], $_SESSION['pn_user']);
        pn_flash('info', 'You have been signed out safely.');
    }
    header('Location: /index.php');
    exit;
}

$error = null;
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!pn_verify_csrf($_POST['csrf_token'] ?? null)) {
        $error = 'Invalid security token. Please reload the page.';
    } else {
        $formMode = (string)($_POST['formMode'] ?? 'login');

        if ($formMode === 'login') {
            $res = pn_api_request('POST', '/auth/login', [
                'identifier' => trim((string)($_POST['identifier'] ?? '')),
                'password' => (string)($_POST['password'] ?? ''),
                'portal' => 'buyer',
            ]);
            if ($res['ok'] && !empty($res['data']['accessToken'])) {
                $_SESSION['pn_token'] = $res['data']['accessToken'];
                $_SESSION['pn_refresh'] = $res['data']['refreshToken'] ?? null;
                $_SESSION['pn_user'] = $res['data']['user'] ?? [];
                pn_flash('success', 'Welcome back, ' . ($_SESSION['pn_user']['fullName'] ?? 'Buyer') . '!');
                header('Location: ' . $redirect);
                exit;
            }
            $error = $res['error'] ?? 'Login failed';
            $mode = 'login';
        } elseif ($formMode === 'register') {
            $payload = [
                'fullName' => trim((string)($_POST['fullName'] ?? '')),
                'phone' => trim((string)($_POST['phone'] ?? '')),
                'email' => trim((string)($_POST['email'] ?? '')) ?: null,
                'password' => (string)($_POST['password'] ?? ''),
                'city' => trim((string)($_POST['city'] ?? '')) ?: null,
                'state' => trim((string)($_POST['state'] ?? '')) ?: null,
            ];
            $otp = trim((string)($_POST['otpCode'] ?? ''));
            if ($otp !== '') {
                $payload['otpCode'] = $otp;
            }
            $res = pn_api_request('POST', '/auth/register/buyer', array_filter($payload, fn($v) => $v !== null));
            if ($res['ok'] && !empty($res['data']['accessToken'])) {
                $_SESSION['pn_token'] = $res['data']['accessToken'];
                $_SESSION['pn_refresh'] = $res['data']['refreshToken'] ?? null;
                $_SESSION['pn_user'] = $res['data']['user'] ?? [];
                pn_flash('success', 'Account registered and verified! Welcome to Property Network.');
                header('Location: /dashboard.php');
                exit;
            }
            $error = $res['error'] ?? 'Registration failed';
            $mode = 'register';
        } elseif ($formMode === 'forgot') {
            $res = pn_api_request('POST', '/auth/reset-password', [
                'target' => trim((string)($_POST['target'] ?? '')),
                'otpCode' => trim((string)($_POST['otpCode'] ?? '')),
                'newPassword' => (string)($_POST['newPassword'] ?? ''),
            ]);
            if ($res['ok']) {
                pn_flash('success', 'Password reset successfully. Please sign in with your new password.');
                header('Location: /auth.php?mode=login');
                exit;
            }
            $error = $res['error'] ?? 'Password reset failed';
            $mode = 'forgot';
        }
    }
}

$pageTitle = match ($mode) {
    'register' => 'Buyer Registration | Property Network',
    'forgot' => 'Reset Password | Property Network',
    default => 'Buyer Sign In | Property Network',
};
$activePage = 'auth';
require_once __DIR__ . '/includes/header.php';
?>

<div class="container py-5">
  <div class="row justify-content-center">
    <div class="col-md-8 col-lg-6">
      <div class="card border-0 shadow-sm rounded-4">
        <div class="card-body p-4 p-md-5">
          <div class="d-flex justify-content-between align-items-center mb-3">
            <div>
              <span class="badge bg-gold text-navy mb-1">BUYER PORTAL</span>
              <h1 class="h3 font-display fw-bold text-navy mb-0">
                <?= $mode === 'register' ? 'Create Buyer Account' : ($mode === 'forgot' ? 'Reset Password via OTP' : 'Sign In to Property Network') ?>
              </h1>
            </div>
          </div>

          <ul class="nav nav-pills nav-fill bg-light p-1 rounded-3 mb-4" role="tablist">
            <li class="nav-item">
              <a class="nav-link <?= $mode === 'login' ? 'active bg-navy text-white' : 'text-dark' ?>" href="/auth.php?mode=login">Sign In</a>
            </li>
            <li class="nav-item">
              <a class="nav-link <?= $mode === 'register' ? 'active bg-navy text-white' : 'text-dark' ?>" href="/auth.php?mode=register">Mobile Register</a>
            </li>
            <li class="nav-item">
              <a class="nav-link <?= $mode === 'forgot' ? 'active bg-navy text-white' : 'text-dark' ?>" href="/auth.php?mode=forgot">Forgot Password</a>
            </li>
          </ul>

          <?php if ($error): ?>
            <div class="alert alert-danger small" role="alert"><?= e($error) ?></div>
          <?php endif; ?>

          <?php if ($mode === 'login'): ?>
            <form method="POST" action="/auth.php?mode=login&redirect=<?= urlencode($redirect) ?>" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="formMode" value="login">

              <div>
                <label for="login-id" class="form-label fw-semibold">Email or Mobile Number</label>
                <input type="text" id="login-id" name="identifier" class="form-control" autocomplete="username" required value="<?= e($_POST['identifier'] ?? 'vikram.patel@example.com') ?>">
              </div>

              <div>
                <label for="login-pw" class="form-label fw-semibold">Password</label>
                <div class="input-group">
                  <input type="password" id="login-pw" name="password" class="form-control" autocomplete="current-password" required value="Buyer@1234">
                  <button type="button" class="btn btn-outline-secondary" data-toggle-password="login-pw" aria-pressed="false" aria-label="Show password">
                    <i class="bi bi-eye" aria-hidden="true"></i>
                  </button>
                </div>
              </div>

              <button type="submit" class="btn btn-navy btn-lg fw-semibold">Sign In</button>
            </form>

            <div class="mt-4 p-3 bg-light rounded-3 small">
              <strong class="text-navy">Demo Buyer Account:</strong>
              <code>vikram.patel@example.com</code> / <code>Buyer@1234</code>
            </div>

          <?php elseif ($mode === 'register'): ?>
            <form method="POST" action="/auth.php?mode=register" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="formMode" value="register">

              <div>
                <label for="reg-name" class="form-label fw-semibold">Full Name <span class="text-danger">*</span></label>
                <input type="text" id="reg-name" name="fullName" class="form-control" autocomplete="name" required value="<?= e($_POST['fullName'] ?? '') ?>">
              </div>

              <div>
                <label for="reg-phone" class="form-label fw-semibold">Mobile Number <span class="text-danger">*</span></label>
                <div class="input-group">
                  <input type="tel" id="reg-phone" name="phone" class="form-control" autocomplete="tel" required placeholder="+919876543219" value="<?= e($_POST['phone'] ?? '') ?>">
                  <button type="button" id="btn-send-otp" class="btn btn-gold fw-semibold" data-target-input="reg-phone" data-purpose="register">
                    Send OTP
                  </button>
                </div>
                <div id="otp-status-msg" class="small text-muted mt-1" aria-live="polite"></div>
              </div>

              <div>
                <label for="reg-otp" class="form-label fw-semibold">6-Digit Mobile OTP</label>
                <input type="text" id="reg-otp" name="otpCode" class="form-control" inputmode="numeric" autocomplete="one-time-code" pattern="\d{6}" maxlength="6" placeholder="123456">
              </div>

              <div>
                <label for="reg-email" class="form-label fw-semibold">Email Address (Optional)</label>
                <input type="email" id="reg-email" name="email" class="form-control" autocomplete="email" value="<?= e($_POST['email'] ?? '') ?>">
              </div>

              <div class="row g-2">
                <div class="col-6">
                  <label for="reg-city" class="form-label fw-semibold">City</label>
                  <input type="text" id="reg-city" name="city" class="form-control" autocomplete="address-level2" value="<?= e($_POST['city'] ?? '') ?>">
                </div>
                <div class="col-6">
                  <label for="reg-state" class="form-label fw-semibold">State</label>
                  <input type="text" id="reg-state" name="state" class="form-control" autocomplete="address-level1" value="<?= e($_POST['state'] ?? '') ?>">
                </div>
              </div>

              <div>
                <label for="reg-pw" class="form-label fw-semibold">Create Password (Min 8 chars) <span class="text-danger">*</span></label>
                <input type="password" id="reg-pw" name="password" class="form-control" autocomplete="new-password" minlength="8" required>
              </div>

              <button type="submit" class="btn btn-navy btn-lg fw-semibold">Create Verified Account</button>
            </form>

          <?php else: ?>
            <form method="POST" action="/auth.php?mode=forgot" class="d-grid gap-3">
              <input type="hidden" name="csrf_token" value="<?= e(pn_csrf_token()) ?>">
              <input type="hidden" name="formMode" value="forgot">

              <div>
                <label for="fp-target" class="form-label fw-semibold">Registered Mobile or Email</label>
                <div class="input-group">
                  <input type="text" id="fp-target" name="target" class="form-control" required>
                  <button type="button" id="btn-send-otp" class="btn btn-gold fw-semibold" data-target-input="fp-target" data-purpose="reset_password">
                    Send OTP
                  </button>
                </div>
                <div id="otp-status-msg" class="small text-muted mt-1" aria-live="polite"></div>
              </div>

              <div>
                <label for="fp-otp" class="form-label fw-semibold">6-Digit OTP</label>
                <input type="text" id="fp-otp" name="otpCode" class="form-control" inputmode="numeric" autocomplete="one-time-code" pattern="\d{6}" maxlength="6" required>
              </div>

              <div>
                <label for="fp-pw" class="form-label fw-semibold">New Password (Min 8 chars)</label>
                <input type="password" id="fp-pw" name="newPassword" class="form-control" autocomplete="new-password" minlength="8" required>
              </div>

              <button type="submit" class="btn btn-navy btn-lg fw-semibold">Reset Password</button>
            </form>
          <?php endif; ?>
        </div>
      </div>
    </div>
  </div>
</div>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
