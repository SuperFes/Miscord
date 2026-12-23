<?php

use App\Http\Controllers\SignupController;
use App\Http\Controllers\SiteController;
use Illuminate\Support\Facades\Route;

Route::get('/', [SignupController::class, 'landing']);
Route::get('/signup', [SignupController::class, 'form']);
Route::get('/welcome', [SignupController::class, 'welcome']);
Route::get('/changelog', [SiteController::class, 'changelog']);
Route::get('/invite/{code}', [SiteController::class, 'invite'])->where('code', '[A-Za-z0-9]{4,64}')->middleware('throttle:lookup');
Route::get('/invite/{code}/icon', [SiteController::class, 'inviteIcon'])->where('code', '[A-Za-z0-9]{4,64}')->middleware('throttle:lookup');

Route::get('/signup/challenge', [SignupController::class, 'challenge'])->middleware('throttle:challenge');
Route::post('/signup/code', [SignupController::class, 'code'])->middleware('throttle:lookup');
Route::post('/signup/username', [SignupController::class, 'username'])->middleware('throttle:lookup');
Route::post('/signup', [SignupController::class, 'store'])->middleware('throttle:signup');
