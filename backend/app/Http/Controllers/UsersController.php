<?php

namespace App\Http\Controllers;

use App\Mail\RegisterOtpMail;
use App\Models\User;
use App\Services\AuditLogService;
use App\Services\AuthService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Validation\Rules\Password;
use Illuminate\Validation\ValidationException;

class UsersController extends Controller
{
    public function __construct(
        private readonly AuthService $authService,
        private readonly AuditLogService $auditService,
    ) {}

    /**
     * Kirim kode OTP 6 digit ke email sebelum akun didaftarkan.
     */
    public function sendRegisterOtp(Request $request): JsonResponse
    {
        if (is_string($request->input('email'))) {
            $request->merge([
                'email' => $this->authService->normalizeEmail($request->input('email')),
            ]);
        }

        $request->validate([
            'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
        ]);

        $email = (string) $request->input('email');
        $otpRequest = $this->authService->requestOtp($email, 'register');

        if ($otpRequest['retry_after'] !== null) {
            $retryAfter = $otpRequest['retry_after'];

            return response()
                ->json([
                    'message' => "Mohon tunggu {$retryAfter} detik sebelum meminta kode baru.",
                    'retry_after' => $retryAfter,
                ], 429)
                ->header('Retry-After', (string) $retryAfter);
        }

        try {
            Mail::to($email)->send(
                new RegisterOtpMail($otpRequest['otp'], $this->authService->otpExpiryMinutes())
            );
        } catch (\Throwable $e) {
            Log::error('Gagal mengirim OTP registrasi.', [
                'email' => $email,
                'error' => $e->getMessage(),
            ]);

            return response()->json([
                'message' => 'Gagal mengirim kode verifikasi ke email. Silakan coba lagi.',
            ], 500);
        }

        return response()->json([
            'message' => 'Kode verifikasi sedang dikirim ke email Anda.',
            'expires_in' => $this->authService->otpExpiryMinutes() * 60,
        ]);
    }

    /**
     * Verifikasi kode OTP 6 digit dan kembalikan registration_token sementara.
     */
    public function verifyRegisterOtp(Request $request): JsonResponse
    {
        if (is_string($request->input('email'))) {
            $request->merge([
                'email' => $this->authService->normalizeEmail($request->input('email')),
            ]);
        }

        $request->validate([
            'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
            'code' => ['required', 'string', 'regex:/^[0-9]{6}$/'],
        ]);

        $email = (string) $request->input('email');
        $code = trim((string) $request->input('code'));

        try {
            $registrationToken = $this->authService->verifyOtp($email, $code, 'register');
        } catch (ValidationException $e) {
            // Akun belum ada pada tahap ini, sehingga pelaku tercatat 'unknown'.
            $this->auditService->logActivity($request, null, 'VERIFY_OTP', 'users', 'FAILED');

            throw $e;
        }

        return response()->json([
            'message' => 'Kode verifikasi valid.',
            'registration_token' => $registrationToken,
            'expires_in' => $this->authService->resetTokenTtlMinutes() * 60,
        ]);
    }

    /**
     * Selesaikan pendaftaran akun setelah email terverifikasi via registration_token.
     */
    public function register(Request $request): JsonResponse
    {
        if (is_string($request->input('email'))) {
            $request->merge([
                'email' => $this->authService->normalizeEmail($request->input('email')),
            ]);
        }

        $validated = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
            'registration_token' => ['required', 'string'],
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

        $this->authService->consumeRegistrationToken(
            $validated['email'],
            (string) $validated['registration_token'],
        );

        $user = User::create([
            'email' => $validated['email'],
            'password' => Hash::make($validated['password']),
        ]);

        $token = $user->createToken('auth_token')->plainTextToken;

        $this->auditService->logActivity(
            $request,
            $user,
            'USER_REGISTER_SUCCESS',
            'Mobile Register API',
            'SUCCESS',
            ['endpoint' => $request->path()],
        );

        return response()->json([
            'message' => 'Registration successful',
            'user' => [
                'id' => $user->id,
                'email' => $user->email,
            ],
            'access_token' => $token,
            'token_type' => 'Bearer',
        ], 201);
    }

    public function login(Request $request): JsonResponse
    {
        if (is_string($request->input('email'))) {
            $request->merge(['email' => strtolower(trim($request->input('email')))]);
        }

        $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required'],
        ]);

        $user = User::whereRaw('LOWER(email) = ?', [$request->email])->first();

        // 1. Kondisi jika Login Gagal (Password salah atau User tidak ditemukan)
        if (! $user || ! Hash::check($request->password, $user->password)) {
            $this->auditService->logActivity(
                $request,
                $user,
                'USER_LOGIN_FAILED',
                'Mobile Login API',
                'FAILED',
                ['endpoint' => $request->path()],
            );

            throw ValidationException::withMessages([
                'email' => ['The provided credentials are incorrect.'],
            ]);
        }

        // 2. Kondisi jika Login Berhasil
        $token = $user->createToken('auth_token')->plainTextToken;

        $this->auditService->logActivity(
            $request,
            $user,
            'USER_LOGIN_SUCCESS',
            'Mobile Login API',
            'SUCCESS',
            ['endpoint' => $request->path()],
        );

        return response()->json([
            'message' => 'Login successful',
            'user' => [
                'id' => $user->id,
                'email' => $user->email,
            ],
            'access_token' => $token,
            'token_type' => 'Bearer',
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()->delete();

        $this->auditService->logActivity(
            $request,
            $request->user(),
            'USER_LOGOUT',
            'Mobile Logout API',
        );

        return response()->json([
            'message' => 'Logged out successfully',
        ]);
    }

    public function getProfile(Request $request): JsonResponse
    {
        $user = $request->user();

        return response()->json([
            'user' => [
                'id' => $user->id,
                'email' => $user->email,
            ],
        ]);
    }
}
