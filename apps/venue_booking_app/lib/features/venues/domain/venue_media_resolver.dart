import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

/// Deterministic bundled asset mapping for venues, add-ons, categories, layouts,
/// and safe avatar/banner previews.
abstract final class VenueMediaResolver {
  static const Map<String, String> _venueAssetsByStem = {
    'main_auditorium': 'assets/venues/main_auditorium@card.webp',
    'auditorium': 'assets/venues/main_auditorium@card.webp',
    'sjb_auditorium': 'assets/venues/main_auditorium@card.webp',
    'csc_seminar': 'assets/venues/csc_seminar@card.webp',
    'cs_seminar': 'assets/venues/csc_seminar@card.webp',
    'dept_seminar': 'assets/venues/dept_seminar@card.webp',
    'seminar': 'assets/venues/dept_seminar@card.webp',
    'boardroom': 'assets/venues/boardroom@card.webp',
    'conference': 'assets/venues/boardroom@card.webp',
    'gallery': 'assets/venues/gallery@card.webp',
    'exhibition': 'assets/venues/gallery@card.webp',
    'stadium': 'assets/venues/stadium@card.webp',
    'outdoor': 'assets/venues/stadium@card.webp',
    'sports': 'assets/venues/stadium@card.webp',
  };

  static const Map<String, String> _categoryCardAssets = {
    'auditorium': 'assets/categories/auditorium@card.webp',
    'conference': 'assets/categories/conference@card.webp',
    'seminar': 'assets/categories/seminar_hall@card.webp',
    'seminar_hall': 'assets/categories/seminar_hall@card.webp',
    'gallery': 'assets/categories/gallery@card.webp',
    'outdoor': 'assets/categories/outdoor@card.webp',
    'sports': 'assets/categories/sports@card.webp',
  };

  static const Map<String, String> _layoutAssets = {
    'theatre': 'assets/layouts/theatre.webp',
    'classroom': 'assets/layouts/classroom.webp',
    'banquet': 'assets/layouts/banquet.webp',
    'cabaret': 'assets/layouts/cabaret.webp',
  };

  /// Maps any venue slug, category, or fake `*_01@card.webp` URL into a valid
  /// bundled asset path under `assets/venues/` or `assets/categories/`.
  static String resolveVenuePosterAsset({
    required String slug,
    String? category,
    String? rawUrl,
  }) {
    final candidate = (rawUrl ?? '').toLowerCase();
    final normSlug = slug.toLowerCase().replaceAll('-', '_');
    for (final entry in _venueAssetsByStem.entries) {
      if (candidate.contains(entry.key) || normSlug.contains(entry.key)) {
        return entry.value;
      }
    }
    final normCat = (category ?? '').toLowerCase().replaceAll('-', '_');
    for (final entry in _venueAssetsByStem.entries) {
      if (normCat.contains(entry.key)) {
        return entry.value;
      }
    }
    return 'assets/venues/main_auditorium@card.webp';
  }

  /// Returns `true` when [url] points to a hosted/uploaded image rather than
  /// an empty value, bundled `asset://`/`assets/` path, or `assets.local`
  /// placeholder.
  static bool isRealUploadedUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('asset://') ||
        trimmed.startsWith('assets/')) {
      return false;
    }
    final lower = trimmed.toLowerCase();
    if (lower == 'assets.local' || lower.startsWith('assets.local/')) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    if (host == 'assets.local' || host.endsWith('.assets.local')) {
      return false;
    }
    if (trimmed.startsWith('/')) {
      return !trimmed.startsWith('//') && !trimmed.startsWith('/assets/');
    }
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  /// Resolves the best real uploaded photo URL from [media] when running against
  /// a live backend (`!useFakeApi`), normalizing relative or loopback URLs
  /// against [originBaseUrl]. Returns `null` when [useFakeApi] is `true` or
  /// when [media] only contains placeholders.
  static String? resolveUploadedCoverUrl(
    VenueMediaDto? media, {
    required bool useFakeApi,
    String? originBaseUrl,
    bool preferThumb = true,
  }) {
    if (useFakeApi || media == null || media.kind != MediaKind.photo) {
      return null;
    }
    final candidates = preferThumb
        ? <String>[media.thumbUrl, media.cardUrl, media.heroUrl, media.fullUrl]
        : <String>[media.cardUrl, media.heroUrl, media.fullUrl, media.thumbUrl];
    for (final raw in candidates) {
      final trimmed = raw.trim();
      if (!isRealUploadedUrl(trimmed)) continue;
      final normalized =
          (originBaseUrl != null && originBaseUrl.trim().isNotEmpty)
              ? normalizeRemoteUrl(trimmed, originBaseUrl: originBaseUrl)
              : trimmed;
      if (isRealUploadedUrl(normalized)) {
        return normalized;
      }
    }
    return null;
  }

  /// Normalizes any `VenueMediaDto` URL into a loadable local `asset://` URL when
  /// pointing to non-bundled `_01/_02` or local host placeholders, preserving real
  /// live HTTP/HTTPS backend URLs when [useFakeApi] is false.
  static String resolveMediaUrl(
    String rawUrl, {
    required String venueSlug,
    required bool useFakeApi,
    String? category,
    String? originBaseUrl,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return 'asset://${resolveVenuePosterAsset(slug: venueSlug, category: category)}';
    }
    final normalized =
        (originBaseUrl != null && originBaseUrl.trim().isNotEmpty)
            ? normalizeRemoteUrl(trimmed, originBaseUrl: originBaseUrl)
            : trimmed;
    if (!useFakeApi &&
        isRealUploadedUrl(normalized) &&
        (normalized.startsWith('http://') ||
            normalized.startsWith('https://'))) {
      return normalized;
    }
    if (normalized.startsWith('asset://')) {
      final path = normalized.substring('asset://'.length);
      if (path.contains('@card.webp') &&
          !RegExp(r'_\d{2}@card\.webp').hasMatch(path)) {
        return normalized;
      }
    }
    return 'asset://${resolveVenuePosterAsset(slug: venueSlug, category: category, rawUrl: normalized)}';
  }

  /// Builds a rich multi-photo swipeable gallery for venue cards and lightboxes.
  static List<VenueMediaDto> buildVenueGallery({
    required String slug,
    required String name,
    required bool useFakeApi,
    String? category,
    String? originBaseUrl,
    VenueMediaDto? coverMedia,
    List<VenueMediaDto> media = const [],
  }) {
    final out = <VenueMediaDto>[];
    final seenUrls = <String>{};

    final hasRealBackendGallery = !useFakeApi &&
        ((coverMedia != null &&
                (isRealUploadedUrl(coverMedia.thumbUrl) ||
                    isRealUploadedUrl(coverMedia.cardUrl) ||
                    isRealUploadedUrl(coverMedia.heroUrl) ||
                    isRealUploadedUrl(coverMedia.fullUrl))) ||
            media.any(
              (m) =>
                  m.kind == MediaKind.photo &&
                  (isRealUploadedUrl(m.thumbUrl) ||
                      isRealUploadedUrl(m.cardUrl) ||
                      isRealUploadedUrl(m.heroUrl) ||
                      isRealUploadedUrl(m.fullUrl)),
            ));

    void addItem(VenueMediaDto raw) {
      final candidate = raw.cardUrl.isNotEmpty
          ? raw.cardUrl
          : (raw.heroUrl.isNotEmpty
              ? raw.heroUrl
              : (raw.fullUrl.isNotEmpty ? raw.fullUrl : raw.thumbUrl));
      if (hasRealBackendGallery && !isRealUploadedUrl(candidate)) {
        return;
      }
      final url = resolveMediaUrl(
        candidate,
        venueSlug: slug,
        useFakeApi: useFakeApi,
        category: category,
        originBaseUrl: originBaseUrl,
      );
      if (!seenUrls.add(url)) return;
      out.add(
        VenueMediaDto(
          id: raw.id,
          kind: raw.kind,
          thumbUrl: raw.thumbUrl.isNotEmpty
              ? resolveMediaUrl(
                  raw.thumbUrl,
                  venueSlug: slug,
                  useFakeApi: useFakeApi,
                  category: category,
                  originBaseUrl: originBaseUrl,
                )
              : url,
          cardUrl: url,
          heroUrl: resolveMediaUrl(
            raw.heroUrl.isNotEmpty ? raw.heroUrl : url,
            venueSlug: slug,
            useFakeApi: useFakeApi,
            category: category,
            originBaseUrl: originBaseUrl,
          ),
          fullUrl: resolveMediaUrl(
            raw.fullUrl.isNotEmpty ? raw.fullUrl : url,
            venueSlug: slug,
            useFakeApi: useFakeApi,
            category: category,
            originBaseUrl: originBaseUrl,
          ),
          blurhash: raw.blurhash,
          caption: raw.caption,
          sortOrder: raw.sortOrder,
          isCover: raw.isCover,
        ),
      );
    }

    if (hasRealBackendGallery) {
      if (coverMedia != null && coverMedia.kind == MediaKind.photo) {
        addItem(coverMedia);
      }
      for (final item in media) {
        if (item.kind == MediaKind.photo && item.isCover) {
          addItem(item);
        }
      }
      for (final item in media) {
        if (item.kind == MediaKind.photo) {
          addItem(item);
        }
      }
      if (out.isNotEmpty) {
        return out;
      }
    }

    if (coverMedia != null) addItem(coverMedia);
    for (final item in media) {
      if (item.kind == MediaKind.photo) addItem(item);
    }

    if (hasRealBackendGallery && out.isNotEmpty) {
      return out;
    }

    // Ensure every venue card exposes >= 3 tactile architectural angles for
    // swipeable Explore multi-photo cards and FullScreenGalleryViewer.
    final fallbackPlates = <({String path, String caption})>[
      (
        path: 'asset://${resolveVenuePosterAsset(slug: slug, category: category)}',
        caption: '$name — Primary view',
      ),
      (
        path: 'asset://${resolveCategoryCardAsset(category ?? 'auditorium')}',
        caption: '$name — Interior & seating perspective',
      ),
      (
        path: 'asset://assets/layouts/theatre.webp',
        caption: '$name — Standard acoustic arrangement',
      ),
      (
        path: 'asset://assets/hero/intro_hero@card.webp',
        caption: '$name — Campus foyer approach',
      ),
    ];

    var idx = 0;
    while (out.length < 3 && idx < fallbackPlates.length) {
      final plate = fallbackPlates[idx++];
      if (!seenUrls.add(plate.path)) continue;
      out.add(
        VenueMediaDto(
          id: 'plate-$slug-$idx',
          kind: MediaKind.photo,
          thumbUrl: plate.path,
          cardUrl: plate.path,
          heroUrl: plate.path,
          fullUrl: plate.path,
          blurhash: coverMedia?.blurhash ?? 'L6PZfSi_.AyE_3t7t7R**0o#DgR4',
          caption: plate.caption,
          sortOrder: out.length,
          isCover: out.isEmpty,
        ),
      );
    }
    return out;
  }

  /// Resolves an add-on's imageUrl, slug, or title into an `asset://` or remote URL.
  static String resolveAddonImageUrl(
    AddonDto addon, {
    required bool useFakeApi,
  }) {
    final raw = addon.imageUrl?.trim();
    if (raw != null && raw.isNotEmpty) {
      if (raw.startsWith('asset://')) return raw;
      if (!useFakeApi &&
          (raw.startsWith('http://') || raw.startsWith('https://')) &&
          !raw.contains('localhost') &&
          !raw.contains('127.0.0.1')) {
        return raw;
      }
    }

    final key = '${addon.slug ?? ''} ${addon.id} ${addon.name}'.toLowerCase();
    if (key.contains('mic')) {
      return 'asset://assets/addons/wireless_mic@card.webp';
    }
    if (key.contains('chair') || key.contains('seat')) {
      return 'asset://assets/addons/chairs@card.webp';
    }
    if (key.contains('table') || key.contains('desk') && key.contains('banquet')) {
      return 'asset://assets/addons/tables@card.webp';
    }
    if (key.contains('registration') || key.contains('counter')) {
      return 'asset://assets/addons/registration_desk@card.webp';
    }
    if (key.contains('stage') || key.contains('riser')) {
      return 'asset://assets/addons/stage_extension@card.webp';
    }
    if (key.contains('speaker') || key.contains('sound') || key.contains('pa')) {
      return 'asset://assets/addons/speakers@card.webp';
    }
    if (key.contains('project') || key.contains('screen') || key.contains('led')) {
      return 'asset://assets/addons/projector@card.webp';
    }
    if (key.contains('podium') || key.contains('lectern')) {
      return 'asset://assets/addons/podium@card.webp';
    }
    if (key.contains('light')) {
      return 'asset://assets/addons/lighting@card.webp';
    }
    if (key.contains('stream') || key.contains('camera') || key.contains('video')) {
      return 'asset://assets/addons/live_stream@card.webp';
    }
    if (key.contains('power') || key.contains('backup') || key.contains('ups') || key.contains('gen')) {
      return 'asset://assets/addons/power_backup@card.webp';
    }
    if (key.contains('ac') || key.contains('hvac') || key.contains('cool')) {
      return 'asset://assets/addons/ac_boost@card.webp';
    }
    return 'asset://assets/addons/chairs@card.webp';
  }

  /// Resolves a category key to its crisp bundled category card asset.
  static String resolveCategoryCardAsset(String categoryKey) {
    final norm = categoryKey.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    return _categoryCardAssets[norm] ?? 'assets/categories/auditorium@card.webp';
  }

  /// Resolves an architectural seating layout key or label to an isometric WebP plate.
  static String resolveLayoutAsset(String layoutKeyOrName) {
    final norm = layoutKeyOrName.trim().toLowerCase();
    for (final entry in _layoutAssets.entries) {
      if (norm.contains(entry.key)) return entry.value;
    }
    if (norm.contains('board') || norm.contains('round')) {
      return 'assets/layouts/banquet.webp';
    }
    if (norm.contains('u-shape') || norm.contains('workshop')) {
      return 'assets/layouts/classroom.webp';
    }
    if (norm.contains('custom') || norm.contains('open')) {
      return 'assets/layouts/cabaret.webp';
    }
    return 'assets/layouts/theatre.webp';
  }

  /// Formats an [AddonUnit] into compact display text.
  static String formatAddonUnit(AddonUnit unit) {
    return switch (unit) {
      AddonUnit.piece => 'unit',
      AddonUnit.hour => 'hour',
      AddonUnit.event => 'booking',
    };
  }

  /// Returns an error-safe [ImageProvider] for [AppAvatar], supporting memory previews,
  /// bundled assets, data URIs, and normalized local/remote URLs.
  static ImageProvider? resolveAvatarProvider({
    required bool useFakeApi,
    String? photoUrl,
    List<int>? memoryBytes,
    String? originBaseUrl,
  }) {
    if (memoryBytes != null && memoryBytes.isNotEmpty) {
      return MemoryImage(
        memoryBytes is Uint8List
            ? memoryBytes
            : Uint8List.fromList(memoryBytes),
      );
    }
    final raw = photoUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final normalized =
        (originBaseUrl != null && originBaseUrl.trim().isNotEmpty)
            ? normalizeRemoteUrl(raw, originBaseUrl: originBaseUrl)
            : raw;
    if (normalized.startsWith('asset://')) {
      final path = normalized.substring('asset://'.length);
      if (path.startsWith('packages/design_system/')) {
        return AssetImage(
          path.substring('packages/design_system/'.length),
          package: 'design_system',
        );
      }
      return AssetImage(path);
    }
    if (normalized.startsWith('data:')) {
      try {
        final data = Uri.parse(normalized).data;
        if (data != null) {
          return MemoryImage(data.contentAsBytes());
        }
      } catch (_) {}
    }
    if (normalized.startsWith('http://') || normalized.startsWith('https://')) {
      if (!useFakeApi ||
          (!normalized.contains('localhost') &&
              !normalized.contains('127.0.0.1'))) {
        return NetworkImage(normalized);
      }
    }
    return null;
  }
}
