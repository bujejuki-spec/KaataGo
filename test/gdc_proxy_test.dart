// Penjaga proxy GDCPay.
//
// GDC mewajibkan IP pemanggil masuk whitelist. Edge Function Supabase
// tidak punya IP keluar yang tetap, jadi panggilannya dibelokkan lewat
// VPS ber-IP tetap milik kita. Yang dijaga di sini: jalur tidak boleh
// bergeser (tanda tangan SNAP menghitungnya), proxy tidak boleh jadi
// pintu terbuka, dan rahasia penandatangan tidak boleh ikut ke VPS.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final klien =
      File('supabase/functions/_shared/gdc_klien.ts').readAsStringSync();
  final proxy = File('server/gdc-proxy/proxy.mjs').readAsStringSync();

  group('Pembelokan di Edge Function', () {
    test('proxy hanya dipakai kalau GDC_PROXY_URL diset', () {
      expect(klien, contains('Deno.env.get("GDC_PROXY_URL")'));
      expect(klien, contains('if (!proxy) return'));
    });

    test('jalurnya diteruskan utuh', () {
      // Tanda tangan SNAP ikut menghitung jalur. Satu karakter bergeser
      // berarti 401 tanpa keterangan — dan tidak ada pesan galat yang
      // menunjukkan bagian mana yang meleset.
      expect(klien, contains(r'${proxy.replace(/\/+$/, "")}${jalur}'));
    });

    test('tujuan sebenarnya dititipkan, bukan disetel di VPS', () {
      // Supaya satu proxy melayani sandbox dan produksi, dan yang
      // menentukan tetap gdc_config — bukan setelan di VPS yang
      // gampang ketinggalan saat pindah ke produksi.
      expect(klien, contains('"X-Proxy-Target": konfig.baseUrl'));
    });

    test('kedua panggilan ikut dibelokkan, bukan cuma salah satu', () {
      // Token lewat jalur lain dari panggilan transaksional. Kalau cuma
      // satu yang dibelokkan, yang satunya keluar dari IP Supabase dan
      // ditolak GDC.
      expect('alamatKeluar('.allMatches(klien).length, greaterThanOrEqualTo(3));
      expect(klien, contains('alamatKeluar(konfig, JALUR_TOKEN)'));
      expect(klien, contains('alamatKeluar(konfig, jalur)'));
    });
  });

  group('Proxy di VPS', () {
    test('menolak tujuan selain gdc.co.id', () {
      // Tanpa ini, siapa pun yang tahu secretnya punya proxy terbuka
      // yang lalu lintasnya keluar dari IP kita — IP yang terdaftar di
      // jaringan sebuah penyedia pembayaran.
      expect(proxy, contains(r'/^https:\/\/[a-z0-9.-]+\.gdc\.co\.id$/'));
    });

    test('secret dibandingkan tanpa bocor lewat waktu', () {
      expect(proxy, contains('samaAman'));
      expect(proxy, contains('beda |='));
    });

    test('menolak secret yang kosong atau pendek', () {
      expect(proxy, contains('SECRET.length < 32'));
    });

    test('tidak pernah memegang kunci penandatangan', () {
      // Yang lewat sudah berupa permintaan jadi, lengkap dengan tanda
      // tangannya. VPS yang jatuh ke tangan orang hanya memberi
      // kemampuan meneruskan, bukan menandatangani.
      for (final rahasia in [
        'GDC_PRIVATE_KEY',
        'GDC_CLIENT_SECRET',
        'privateKey',
        'tandaTangan',
      ]) {
        expect(proxy, isNot(contains(rahasia)),
            reason: '$rahasia tidak boleh ada di proxy.mjs');
      }
    });

    test('header titipan proxy tidak ikut diteruskan ke GDC', () {
      expect(proxy, contains('n.startsWith("x-proxy-")'));
    });
  });
}
