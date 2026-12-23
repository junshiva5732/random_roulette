import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_ids.dart';

/// 전면 광고 / 보상형 광고를 미리 로드해 두고 필요할 때 보여주는 싱글톤.
///
/// 배너는 화면마다 붙어야 하므로 [BannerAdWidget] 에서 개별 관리한다.
class AdManager {
  AdManager._();
  static final AdManager instance = AdManager._();

  InterstitialAd? _interstitial;
  RewardedAd? _rewarded;

  /// 전면 광고 노출 빈도: [interstitialEvery] 번째 요청마다 한 번.
  /// 3 이면 룰렛을 3번 돌릴 때마다 한 번 (결과 창을 닫을 때). 이탈률을 보고 조정한다.
  int _interstitialRequests = 0;
  static const interstitialEvery = 3;

  Future<void> init() async {
    await MobileAds.instance.initialize();
    loadInterstitial();
    loadRewarded();
  }

  // ---------------------------------------------------------------- 전면 광고

  void loadInterstitial() {
    InterstitialAd.load(
      adUnitId: AdIds.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (err) {
          debugPrint('Interstitial load failed: $err');
          _interstitial = null;
        },
      ),
    );
  }

  /// 로드된 전면 광고가 있고 노출 차례이면 보여준다. 없으면 그냥 넘어간다.
  /// 광고 유무와 무관하게 [onDone] 은 반드시 호출된다.
  void showInterstitialThen(VoidCallback onDone) {
    _interstitialRequests++;
    final ad = _interstitial;
    if (ad == null || _interstitialRequests % interstitialEvery != 0) {
      onDone();
      return;
    }
    _interstitial = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        loadInterstitial();
        onDone();
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        ad.dispose();
        loadInterstitial();
        onDone();
      },
    );
    ad.show();
  }

  // -------------------------------------------------------------- 보상형 광고

  bool get isRewardedReady => _rewarded != null;
  int _rewardedRetries = 0;

  void loadRewarded() {
    RewardedAd.load(
      adUnitId: AdIds.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _rewardedRetries = 0;
        },
        onAdFailedToLoad: (err) {
          debugPrint('Rewarded load failed: $err');
          _rewarded = null;
          // 네트워크가 잠깐 끊겼을 때 보상 버튼이 계속 "준비 중"에 머물지 않게 몇 번 다시 불러온다.
          if (_rewardedRetries < 5) {
            _rewardedRetries++;
            Future.delayed(Duration(seconds: 20 * _rewardedRetries), () {
              if (_rewarded == null) loadRewarded();
            });
          }
        },
      ),
    );
  }

  /// 보상형 광고를 보여주고, 사용자가 끝까지 봤을 때만 [onReward] 를 호출한다.
  /// 광고가 닫히면(보상 여부와 무관하게) [onClosed] 를 호출한다.
  /// 광고가 준비 안 됐으면 false 를 반환하고 아무것도 하지 않는다.
  bool showRewarded({required VoidCallback onReward, VoidCallback? onClosed}) {
    final ad = _rewarded;
    if (ad == null) return false;
    _rewarded = null;
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        loadRewarded();
        if (earned) onReward();
        onClosed?.call();
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        ad.dispose();
        loadRewarded();
        onClosed?.call();
      },
    );
    ad.show(onUserEarnedReward: (_, __) => earned = true);
    return true;
  }
}
