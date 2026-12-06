import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/tokens.dart';
import '../../data/purchases/purchase_service.dart';

/// Settings → Remove ads (a one-time purchase), Restore purchases (both
/// stores want the button), and Ad privacy choices where the law asks for
/// them (EU, UK). Hidden with no store and no ad network (tests, the web
/// preview).
class AdsSection extends ConsumerStatefulWidget {
  const AdsSection({super.key});

  /// How long Restore purchases waits for the store's answer.
  static const restoreWait = Duration(seconds: 3);

  @override
  ConsumerState<AdsSection> createState() => _AdsSectionState();
}

class _AdsSectionState extends ConsumerState<AdsSection> {
  late final Future<String?> _price =
      ref.read(purchaseServiceProvider)?.priceOf(Products.removeAds) ??
      Future.value();
  late final Future<bool> _privacyChoices =
      ref.read(adServiceProvider)?.privacyOptionsRequired() ??
      Future.value(false);
  bool _busy = false;
  String? _note;

  Future<void> _buy() async {
    final store = ref.read(purchaseServiceProvider);
    if (store == null || _busy) return;
    final analytics = ref.read(analyticsProvider);
    setState(() {
      _busy = true;
      _note = null;
    });
    final outcome = await store.buy(Products.removeAds);
    if (outcome == PurchaseOutcome.bought) {
      analytics.log('purchase', {'product': Products.removeAds});
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = switch (outcome) {
        PurchaseOutcome.bought => 'Ads removed. Thank you!',
        PurchaseOutcome.pending =>
          'Waiting for the store to confirm your payment.',
        PurchaseOutcome.cancelled => null,
        PurchaseOutcome.failed =>
          'The purchase didn’t go through. Please try again.',
        PurchaseOutcome.unavailable => 'Remove ads isn’t available right now.',
      };
    });
  }

  Future<void> _restore() async {
    final store = ref.read(purchaseServiceProvider);
    if (store == null || _busy) return;
    setState(() {
      _busy = true;
      _note = 'Looking for your purchases…';
    });
    await store.restore();
    // The store answers through the purchase updates.
    await Future<void>.delayed(AdsSection.restoreWait);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = ref.read(noAdsProvider)
          ? 'Purchases restored.'
          : 'No purchases found for this store account.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(purchaseServiceProvider);
    final ads = ref.watch(adServiceProvider);
    if (store == null && ads == null) return const SizedBox.shrink();
    final noAds = ref.watch(noAdsProvider);
    const bold = TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700);
    const small = TextStyle(fontSize: AppText.label);

    return Column(
      children: [
        const Divider(height: 20),
        if (store != null) ...[
          if (noAds)
            const ListTile(
              key: Key('ads-removed'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.verified_rounded, color: AppColors.primary),
              title: Text('Ads removed', style: bold),
              subtitle: Text(
                'Thank you for supporting Bead Bloom!',
                style: small,
              ),
            )
          else
            FutureBuilder<String?>(
              future: _price,
              builder: (context, price) => ListTile(
                key: const Key('remove-ads'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.block_rounded,
                  color: AppColors.secondaryText,
                ),
                title: const Text('Remove ads', style: bold),
                subtitle: Text(
                  price.connectionState == ConnectionState.done &&
                          price.data == null
                      ? 'Not available in this version yet.'
                      : 'No more ads between levels. Ads for rewards stay '
                            'your choice.',
                  style: small,
                ),
                trailing: price.data == null
                    ? null
                    : Text(
                        price.data!,
                        key: const Key('remove-ads-price'),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                enabled: !_busy && price.data != null,
                onTap: _buy,
              ),
            ),
          ListTile(
            key: const Key('restore-purchases'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.restore_rounded,
              color: AppColors.secondaryText,
            ),
            title: const Text('Restore purchases', style: bold),
            enabled: !_busy,
            onTap: _restore,
          ),
        ],
        if (ads != null)
          FutureBuilder<bool>(
            future: _privacyChoices,
            builder: (context, needed) => needed.data == true
                ? ListTile(
                    key: const Key('ad-privacy'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.tune_rounded,
                      color: AppColors.secondaryText,
                    ),
                    title: const Text('Ad privacy choices', style: bold),
                    onTap: ads.showPrivacyOptions,
                  )
                : const SizedBox.shrink(),
          ),
        if (_note != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              _note!,
              key: const Key('ads-note'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.inkSoft,
                fontSize: AppText.label,
              ),
            ),
          ),
      ],
    );
  }
}
