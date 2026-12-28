<?php

namespace App\Http\Controllers;

use App\Mail\ResetPasswordOtpMail;
use App\Models\User;
use App\Services\AuditLogService;
use App\Services\AuthService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Validation\Rules\Password;
use Illuminate\Validation\ValidationException;

class ChangePasswordController extends Controller
{
    public function __construct(
        private readonly AuthService $authService,
        private readonly AuditLogService $auditService,
    ) {}

    /**
     * Ganti kata sandi untuk pengguna yang sedang terautentikasi.
     */
    public function changePassword(Request $request): JsonResponse
    {
        $request->validate([
            'current_password' => ['required', 'string'],
            'password' => [
                'required',
                'string',
                'confirmed',
                Password::min(8)
                    ->letters()
                    ->mixedCase()
                    ->numbers()
                    ->symbols(),
            ],
        ]);

        $user = $request->user();

        if (! Hash::check($request->current_password, $user->password)) {
            throw ValidationException::withMessages([
                'current_password' => ['Kata sandi saat ini tidak cocok.'],
            ]);
        }

        if (Hash::check($request->password, $user->password)) {
            throw ValidationException::withMessages([
                'password' => ['Kata sandi baru tidak boleh sama dengan kata sandi saat ini.'],
            ]);
        }

        DB::transaction(function () use ($request, $user): void {
            $user->update([
                'password' => Hash::make($request->password),
            ]);

            // Cabut token perangkat lain sambil mempertahankan sesi perangkat aktif.
            $currentTokenId = $user->currentAccessToken()?->id;
            $user->tokens()
                ->when($currentTokenId !== null, fn ($q) => $q->where('id', '!=', $currentTokenId))
                ->delete();

            $this->auditService->logActivity($request, $user, 'CHANGE_PASSWORD');
        });

        return response()->json([
            'message' => 'Kata sandi berhasil diperbarui.',
        ]);
    }

    /**
     * Kirim kode OTP 6-digit ke email pengguna.
     *
     * Respons selalu sama untuk email terdaftar maupun tidak terdaftar agar
     * penyerang tidak dapat memakai endpoint ini untuk memetakan akun.
     */
    public function sendResetCode(Request $request): JsonResponse
    {
        $request->validate([
            'email' => ['required', 'string', 'email'],
        ]);

        $email = $this->authService->normalizeEmail((string) $request->input('email'));
        $otpRequest = $this->authService->requestOtp($email);

        if ($otpRequest['retry_after'] !== null) {
            $retryAfter = $otpRequest['retry_after'];

            return response()
                ->json([
                    'message' => "Mohon tunggu {$retryAfter} detik sebelum meminta kode baru.",
                    'retry_after' => $retryAfter,
                ], 429)
                ->header('Retry-After', (string) $retryAfter);
        }

        // Selalu buat entri OTP (termasuk untuk email yang tidak terdaftar)
        // supaya respons verifikasi tidak membocorkan keberadaan akun.
        $user = $this->findUserByEmail($email);

        if ($user !== null) {
            try {
                Mail::to($user->email)->send(
                    new ResetPasswordOtpMail($otpRequest['otp'], $this->authService->otpExpiryMinutes())
                );
            } catch (\Throwable $e) {
                // Jangan bocorkan detail SMTP ke pengguna. Catat untuk admin.
                Log::error('Gagal mengirim OTP reset password.', [
                    'email' => $email,
                    'error' => $e->getMessage(),
                ]);
            }

            $this->auditService->logActivity($request, $user, 'REQUEST_OTP');
        }

        return response()->json([
            'message' => 'Jika email terdaftar, kode verifikasi sedang dikirim ke email Anda.',
            'expires_in' => $this->authService->otpExpiryMinutes() * 60,
        ]);
    }

    /**
     * Verifikasi kode OTP 6 digit dan berikan reset token sementara.
     */
    public function verifyResetCode(Request $request): JsonResponse
    {
        $request->validate([
            'email' => ['required', 'string', 'email'],
            'code' => ['required', 'string', 'regex:/^[0-9]{6}$/'],
        ]);

        $email = $this->authService->normalizeEmail((string) $request->input('email'));
        $code = trim((string) $request->input('code'));

        try {
            $resetToken = $this->authService->verifyOtp($email, $code);
        } catch (ValidationException $e) {
            $this->auditService->logActivity(
                $request,
                $this->findUserByEmail($email),
                'VERIFY_OTP',
                'users',
                'FAILED',
            );

            throw $e;
        }

        $user = $this->findUserByEmail($email);

        if ($user !== null) {
            $this->auditService->logActivity($request, $user, 'VERIFY_OTP');
        }

        return response()->json([
            'message' => 'Kode valid.',
            'reset_token' => $resetToken,
            'expires_in' => $this->authService->resetTokenTtlMinutes() * 60,
        ]);
    }

    /**
     * Simpan password baru menggunakan reset token dari Cache.
     */
    public function resetPassword(Request $request): JsonResponse
    {
        $request->validate([
            'email' => ['required', 'string', 'email'],
            'reset_token' => ['required', 'string'],
            'password' => [
                'required',
                'string',
                'confirmed',
                Password::min(8)
                    ->letters()
                    ->mixedCase()
                    ->numbers()
                    ->symbols(),
            ],
        ]);

        $email = $this->authService->normalizeEmail((string) $request->input('email'));
        $plainResetToken = (string) $request->input('reset_token');

        $this->authService->assertValidResetToken($email, $plainResetToken);

        $user = $this->findUserByEmail($email);

        // Jangan bocorkan keberadaan akun. Token tetap dihapus agar tidak
        // dapat dipakai ulang, lalu kembalikan respons sukses yang seragam.
        if ($user === null) {
            $this->authService->forgetResetToken($email);

            return response()->json([
                'message' => 'Kata sandi berhasil diperbarui. Silakan masuk kembali.',
            ]);
        }

        if (Hash::check((string) $request->input('password'), $user->password)) {
            throw ValidationException::withMessages([
                'password' => ['Kata sandi baru tidak boleh sama dengan kata sandi saat ini.'],
            ]);
        }

        $this->authService->consumeResetToken($email, $plainResetToken);

        DB::transaction(function () use ($user, $request): void {
            $user->forceFill([
                'password' => Hash::make((string) $request->input('password')),
            ])->save();

            // Revokasi seluruh token Sanctum aktif setelah password berubah.
            $user->tokens()->delete();

            $this->auditService->logActivity($request, $user, 'RESET_PASSWORD');
        });

        return response()->json([
            'message' => 'Kata sandi berhasil diperbarui. Silakan masuk kembali.',
        ]);
    }

    private function findUserByEmail(string $email): ?User
    {
        return User::where('email', $email)->first()
            ?? User::whereRaw('LOWER(email) = ?', [$email])->first();
    }
}
