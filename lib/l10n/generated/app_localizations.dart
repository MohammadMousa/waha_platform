import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en')
  ];

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get timeJustNow;

  /// No description provided for @timeAgo.
  ///
  /// In en, this message translates to:
  /// **'{t} ago'**
  String timeAgo(String t);

  /// No description provided for @timeDays.
  ///
  /// In en, this message translates to:
  /// **'{n}d'**
  String timeDays(String n);

  /// No description provided for @timeHours.
  ///
  /// In en, this message translates to:
  /// **'{n}h'**
  String timeHours(String n);

  /// No description provided for @timeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n}m'**
  String timeMinutes(String n);

  /// No description provided for @timeSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n}s'**
  String timeSeconds(String n);

  /// No description provided for @timeAm.
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get timeAm;

  /// No description provided for @timePm.
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get timePm;

  /// No description provided for @offlineLastAttempt.
  ///
  /// In en, this message translates to:
  /// **'Last attempt: {when}'**
  String offlineLastAttempt(String when);

  /// No description provided for @offlineRemovals.
  ///
  /// In en, this message translates to:
  /// **'Removals: {last} in the last check, {total} in total'**
  String offlineRemovals(String last, String total);

  /// No description provided for @offlineRemovalsChecked.
  ///
  /// In en, this message translates to:
  /// **'Last removals check: {when}'**
  String offlineRemovalsChecked(String when);

  /// No description provided for @offlineRemovalsNever.
  ///
  /// In en, this message translates to:
  /// **'Removals: not checked yet'**
  String get offlineRemovalsNever;

  /// No description provided for @offlineRemovalsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Removals: not supported by the server'**
  String get offlineRemovalsUnsupported;

  /// No description provided for @ordersLastAttempt.
  ///
  /// In en, this message translates to:
  /// **'Last send attempt: {when}'**
  String ordersLastAttempt(String when);

  /// No description provided for @offlineLastPull.
  ///
  /// In en, this message translates to:
  /// **'Last successful pull: {when}'**
  String offlineLastPull(String when);

  /// No description provided for @ordersLastAccepted.
  ///
  /// In en, this message translates to:
  /// **'Last accepted by the server: {when}'**
  String ordersLastAccepted(String when);

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Waha'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navCart.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get navCart;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @landingHeadline.
  ///
  /// In en, this message translates to:
  /// **'Scan your products to begin'**
  String get landingHeadline;

  /// No description provided for @landingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No account, no waiting — pick items off the shelf and scan.'**
  String get landingSubtitle;

  /// No description provided for @ctaContinueShopping.
  ///
  /// In en, this message translates to:
  /// **'Continue Shopping'**
  String get ctaContinueShopping;

  /// No description provided for @cartTitle.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get cartTitle;

  /// No description provided for @cartEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Cart is empty'**
  String get cartEmptyTitle;

  /// No description provided for @cartEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scan a product to add it here.'**
  String get cartEmptySubtitle;

  /// No description provided for @cartSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get cartSubtotal;

  /// No description provided for @cartTax.
  ///
  /// In en, this message translates to:
  /// **'Tax'**
  String get cartTax;

  /// No description provided for @cartDiscount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get cartDiscount;

  /// No description provided for @cartOfferApplied.
  ///
  /// In en, this message translates to:
  /// **'Offer applied'**
  String get cartOfferApplied;

  /// No description provided for @cartZeroDueHint.
  ///
  /// In en, this message translates to:
  /// **'Add more items to benefit from the offer'**
  String get cartZeroDueHint;

  /// No description provided for @cartTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get cartTotal;

  /// No description provided for @checkoutButton.
  ///
  /// In en, this message translates to:
  /// **'Buy & Pay'**
  String get checkoutButton;

  /// No description provided for @devicePinDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Device Settings'**
  String get devicePinDialogTitle;

  /// No description provided for @devicePinSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as'**
  String get devicePinSignedInAs;

  /// No description provided for @devicePinLabel.
  ///
  /// In en, this message translates to:
  /// **'Enter device PIN'**
  String get devicePinLabel;

  /// No description provided for @devicePinUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get devicePinUnlock;

  /// No description provided for @commonOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get commonOk;

  /// No description provided for @scanFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan failed'**
  String get scanFailedTitle;

  /// No description provided for @scanNotFoundMessage.
  ///
  /// In en, this message translates to:
  /// **'No product found for barcode {barcode}'**
  String scanNotFoundMessage(String barcode);

  /// No description provided for @scanNotSellableMessage.
  ///
  /// In en, this message translates to:
  /// **'This product is not available for sale right now.'**
  String get scanNotSellableMessage;

  /// Shown on a kiosk in offline mode until the first full download of products, barcodes and payment methods has finished.
  ///
  /// In en, this message translates to:
  /// **'Products are still loading, please wait a moment.'**
  String get offlineNotReady;

  /// No description provided for @couponErrNotFound.
  ///
  /// In en, this message translates to:
  /// **'This coupon code is not valid.'**
  String get couponErrNotFound;

  /// No description provided for @couponErrDisabled.
  ///
  /// In en, this message translates to:
  /// **'This coupon is not active.'**
  String get couponErrDisabled;

  /// No description provided for @couponErrNotYetValid.
  ///
  /// In en, this message translates to:
  /// **'This coupon is not valid yet.'**
  String get couponErrNotYetValid;

  /// No description provided for @couponErrExpired.
  ///
  /// In en, this message translates to:
  /// **'This coupon has expired.'**
  String get couponErrExpired;

  /// No description provided for @couponErrWrongStore.
  ///
  /// In en, this message translates to:
  /// **'This coupon is not valid in this store.'**
  String get couponErrWrongStore;

  /// No description provided for @couponErrUsageLimit.
  ///
  /// In en, this message translates to:
  /// **'This coupon has reached its usage limit.'**
  String get couponErrUsageLimit;

  /// No description provided for @couponErrUserLimit.
  ///
  /// In en, this message translates to:
  /// **'You have reached the usage limit for this coupon.'**
  String get couponErrUserLimit;

  /// No description provided for @couponErrAmountExhausted.
  ///
  /// In en, this message translates to:
  /// **'The discount available with this coupon has been used up.'**
  String get couponErrAmountExhausted;

  /// No description provided for @couponErrUserAmountExhausted.
  ///
  /// In en, this message translates to:
  /// **'You have used up the discount available to you with this coupon.'**
  String get couponErrUserAmountExhausted;

  /// No description provided for @couponErrMinimum.
  ///
  /// In en, this message translates to:
  /// **'The cart total is below the minimum for this coupon.'**
  String get couponErrMinimum;

  /// No description provided for @couponErrNotCombinable.
  ///
  /// In en, this message translates to:
  /// **'This coupon can\'t be combined with the current offers.'**
  String get couponErrNotCombinable;

  /// No description provided for @couponErrNotApplicable.
  ///
  /// In en, this message translates to:
  /// **'No item in the cart qualifies for this coupon.'**
  String get couponErrNotApplicable;

  /// No description provided for @couponErrGeneric.
  ///
  /// In en, this message translates to:
  /// **'The coupon could not be applied.'**
  String get couponErrGeneric;

  /// No description provided for @couponApplied.
  ///
  /// In en, this message translates to:
  /// **'Coupon {code} applied'**
  String couponApplied(String code);

  /// No description provided for @couponRejected.
  ///
  /// In en, this message translates to:
  /// **'Coupon {code}: {reason}'**
  String couponRejected(String code, String reason);

  /// No description provided for @couponDropped.
  ///
  /// In en, this message translates to:
  /// **'Coupon {code} was removed: {reason}'**
  String couponDropped(String code, String reason);

  /// No description provided for @couponStage.
  ///
  /// In en, this message translates to:
  /// **'Coupons can\'t be added at this stage'**
  String get couponStage;

  /// No description provided for @couponNeedItems.
  ///
  /// In en, this message translates to:
  /// **'Add some items to the cart first'**
  String get couponNeedItems;

  /// No description provided for @couponCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server, so the coupon can\'t be checked. Try again when connected.'**
  String get couponCheckFailed;

  /// No description provided for @cartCoupon.
  ///
  /// In en, this message translates to:
  /// **'Coupon {code}'**
  String cartCoupon(String code);

  /// No description provided for @cartCouponRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove coupon'**
  String get cartCouponRemove;

  /// No description provided for @customModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom Mode'**
  String get customModeTitle;

  /// No description provided for @customModeOffSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off: following the server ({server})'**
  String customModeOffSubtitle(String server);

  /// No description provided for @customModeOnSubtitle.
  ///
  /// In en, this message translates to:
  /// **'On: {mode} on this device (server: {server})'**
  String customModeOnSubtitle(String mode, String server);

  /// No description provided for @customModeLevel.
  ///
  /// In en, this message translates to:
  /// **'Offline mode on this device'**
  String get customModeLevel;

  /// No description provided for @customModeApplied.
  ///
  /// In en, this message translates to:
  /// **'Offline mode is now {mode}'**
  String customModeApplied(String mode);

  /// No description provided for @customModePick.
  ///
  /// In en, this message translates to:
  /// **'Pick a mode'**
  String get customModePick;

  /// No description provided for @offlineLevelOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get offlineLevelOff;

  /// No description provided for @offlineLevelCaching.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get offlineLevelCaching;

  /// No description provided for @offlineLevelFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get offlineLevelFull;

  /// No description provided for @offlineDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Offline data'**
  String get offlineDataTitle;

  /// No description provided for @offlineRows.
  ///
  /// In en, this message translates to:
  /// **'{feed}: {count} rows'**
  String offlineRows(String feed, String count);

  /// No description provided for @offlineFullDone.
  ///
  /// In en, this message translates to:
  /// **'(full pull done)'**
  String get offlineFullDone;

  /// No description provided for @offlineRuleOff.
  ///
  /// In en, this message translates to:
  /// **'Switched off on the server: not pulled'**
  String get offlineRuleOff;

  /// No description provided for @offlineRuleEvery.
  ///
  /// In en, this message translates to:
  /// **'Server setting: checked at most every {period}'**
  String offlineRuleEvery(String period);

  /// No description provided for @offlineNotComplete.
  ///
  /// In en, this message translates to:
  /// **'(not complete)'**
  String get offlineNotComplete;

  /// No description provided for @offlineCursor.
  ///
  /// In en, this message translates to:
  /// **'cursor {since} / {afterId}'**
  String offlineCursor(String since, String afterId);

  /// No description provided for @offlineErrorLine.
  ///
  /// In en, this message translates to:
  /// **'error: {error}'**
  String offlineErrorLine(String error);

  /// No description provided for @offlinePullNow.
  ///
  /// In en, this message translates to:
  /// **'Pull now'**
  String get offlinePullNow;

  /// No description provided for @offlineResetStoreMethods.
  ///
  /// In en, this message translates to:
  /// **'Reset store payment methods'**
  String get offlineResetStoreMethods;

  /// No description provided for @offlineResetStoreMethodsAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete the saved per-store payment method settings on this device and download them again for the current store?'**
  String get offlineResetStoreMethodsAsk;

  /// No description provided for @offlinePulling.
  ///
  /// In en, this message translates to:
  /// **'Pulling…'**
  String get offlinePulling;

  /// No description provided for @offlineLastResult.
  ///
  /// In en, this message translates to:
  /// **'Last result ({time}): {message}'**
  String offlineLastResult(String time, String message);

  /// No description provided for @pullDone.
  ///
  /// In en, this message translates to:
  /// **'Pull finished: {count} rows updated'**
  String pullDone(String count);

  /// No description provided for @pullFailed.
  ///
  /// In en, this message translates to:
  /// **'Pull failed: {error}'**
  String pullFailed(String error);

  /// No description provided for @pullNoSession.
  ///
  /// In en, this message translates to:
  /// **'Pull skipped: this device is not signed in'**
  String get pullNoSession;

  /// No description provided for @pullCustomerActive.
  ///
  /// In en, this message translates to:
  /// **'Pull skipped: the screen is in use. Try again when it is idle.'**
  String get pullCustomerActive;

  /// No description provided for @pullModeSkipped.
  ///
  /// In en, this message translates to:
  /// **'No scheduled pull: pulling runs only in full offline mode'**
  String get pullModeSkipped;

  /// No description provided for @pullBusy.
  ///
  /// In en, this message translates to:
  /// **'A pull is already running…'**
  String get pullBusy;

  /// No description provided for @pullServerBusy.
  ///
  /// In en, this message translates to:
  /// **'Pull stopped: the server asked to wait {seconds} seconds'**
  String pullServerBusy(String seconds);

  /// No description provided for @pullAuthStopped.
  ///
  /// In en, this message translates to:
  /// **'Pull stopped: the server refused this device\'s login'**
  String get pullAuthStopped;

  /// No description provided for @ordersTitle.
  ///
  /// In en, this message translates to:
  /// **'Orders to send ({pending} waiting, {dead} failed)'**
  String ordersTitle(String pending, String dead);

  /// No description provided for @ordersAuthStopped.
  ///
  /// In en, this message translates to:
  /// **'Sending is stopped: the server refused this device\'s session.'**
  String get ordersAuthStopped;

  /// No description provided for @ordersAuthStoppedHint.
  ///
  /// In en, this message translates to:
  /// **'The orders are kept and will be sent once the device is signed in again.'**
  String get ordersAuthStoppedHint;

  /// No description provided for @ordersUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid orders: {waiting} waiting, {refused} refused (sent again once paid)'**
  String ordersUnpaid(String waiting, String refused);

  /// No description provided for @ordersNoFailed.
  ///
  /// In en, this message translates to:
  /// **'No failed orders.'**
  String get ordersNoFailed;

  /// No description provided for @ordersTotal.
  ///
  /// In en, this message translates to:
  /// **'{ref}   total {amount} {currency}'**
  String ordersTotal(String ref, String amount, String currency);

  /// No description provided for @ordersMade.
  ///
  /// In en, this message translates to:
  /// **'made {at}'**
  String ordersMade(String at);

  /// No description provided for @ordersRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get ordersRetry;

  /// No description provided for @ordersSendNow.
  ///
  /// In en, this message translates to:
  /// **'Send now'**
  String get ordersSendNow;

  /// No description provided for @ordersSending.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get ordersSending;

  /// No description provided for @sendDone.
  ///
  /// In en, this message translates to:
  /// **'Sent {count} order(s) to the server'**
  String sendDone(String count);

  /// No description provided for @sendNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting to send'**
  String get sendNothing;

  /// No description provided for @sendPartial.
  ///
  /// In en, this message translates to:
  /// **'Sent {sent}; the server rejected {rejected} (see the failed list)'**
  String sendPartial(String sent, String rejected);

  /// No description provided for @sendRejected.
  ///
  /// In en, this message translates to:
  /// **'The server rejected {rejected} order(s) (see the failed list)'**
  String sendRejected(String rejected);

  /// No description provided for @sendFailed.
  ///
  /// In en, this message translates to:
  /// **'Sending failed: {error}'**
  String sendFailed(String error);

  /// No description provided for @sendNoSession.
  ///
  /// In en, this message translates to:
  /// **'Sending skipped: this device is not signed in'**
  String get sendNoSession;

  /// No description provided for @sendAuthStopped.
  ///
  /// In en, this message translates to:
  /// **'Sending stopped: the server refused this device\'s login'**
  String get sendAuthStopped;

  /// No description provided for @sendBusy.
  ///
  /// In en, this message translates to:
  /// **'Already sending…'**
  String get sendBusy;

  /// No description provided for @scanFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Scan failed: {error}'**
  String scanFailedMessage(String error);

  /// No description provided for @scanBlockedUnpaidTitle.
  ///
  /// In en, this message translates to:
  /// **'Order not paid yet'**
  String get scanBlockedUnpaidTitle;

  /// No description provided for @scanBlockedUnpaidMessage.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t paid for this order yet. Please complete payment first.'**
  String get scanBlockedUnpaidMessage;

  /// No description provided for @settingsShowCartMenuKiosk.
  ///
  /// In en, this message translates to:
  /// **'Show cart menu in Kiosk mode'**
  String get settingsShowCartMenuKiosk;

  /// No description provided for @paymentDeclined.
  ///
  /// In en, this message translates to:
  /// **'Payment declined'**
  String get paymentDeclined;

  /// No description provided for @paymentCancelledOnTerminal.
  ///
  /// In en, this message translates to:
  /// **'The payment was cancelled on the card terminal. You can try again.'**
  String get paymentCancelledOnTerminal;

  /// No description provided for @payNoMethods.
  ///
  /// In en, this message translates to:
  /// **'No payment methods available'**
  String get payNoMethods;

  /// No description provided for @successPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get successPaid;

  /// No description provided for @successNewOrder.
  ///
  /// In en, this message translates to:
  /// **'New Order'**
  String get successNewOrder;

  /// No description provided for @successInvoiceQrLabel.
  ///
  /// In en, this message translates to:
  /// **'Scan to view your e-invoice'**
  String get successInvoiceQrLabel;

  /// No description provided for @receiptTitle.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get receiptTitle;

  /// No description provided for @settingsKioskTimers.
  ///
  /// In en, this message translates to:
  /// **'Kiosk idle-recovery timers'**
  String get settingsKioskTimers;

  /// No description provided for @settingsSaveTimers.
  ///
  /// In en, this message translates to:
  /// **'Save Timers'**
  String get settingsSaveTimers;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @navBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get navBrowse;

  /// No description provided for @browseTitle.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get browseTitle;

  /// No description provided for @browseEmpty.
  ///
  /// In en, this message translates to:
  /// **'No products found for this store.'**
  String get browseEmpty;

  /// No description provided for @browseLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load products.'**
  String get browseLoadError;

  /// No description provided for @browseRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get browseRetry;

  /// No description provided for @browseLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load More'**
  String get browseLoadMore;

  /// No description provided for @productDetailAddToCart.
  ///
  /// In en, this message translates to:
  /// **'Add to Cart'**
  String get productDetailAddToCart;

  /// No description provided for @productDetailUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not currently available'**
  String get productDetailUnavailable;

  /// No description provided for @authUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get authUsername;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authLoginCta.
  ///
  /// In en, this message translates to:
  /// **'Log In'**
  String get authLoginCta;

  /// No description provided for @authRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Username and password are required'**
  String get authRequiredError;

  /// No description provided for @authDeviceLogin.
  ///
  /// In en, this message translates to:
  /// **'Device Login'**
  String get authDeviceLogin;

  /// No description provided for @authPinCode.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get authPinCode;

  /// No description provided for @authDeviceLoginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with this device\'s kiosk account'**
  String get authDeviceLoginSubtitle;

  /// No description provided for @stores.
  ///
  /// In en, this message translates to:
  /// **'Stores'**
  String get stores;

  /// No description provided for @profileLogout.
  ///
  /// In en, this message translates to:
  /// **'Log Out'**
  String get profileLogout;

  /// No description provided for @profileLogoutFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign out. Check the connection and try again.'**
  String get profileLogoutFailed;

  /// No description provided for @profileLogin.
  ///
  /// In en, this message translates to:
  /// **'Log In'**
  String get profileLogin;

  /// No description provided for @profileNoStoreSelected.
  ///
  /// In en, this message translates to:
  /// **'No store selected'**
  String get profileNoStoreSelected;

  /// No description provided for @searchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTitle;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search products…'**
  String get searchHint;

  /// No description provided for @categoriesTitle.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categoriesTitle;

  /// No description provided for @viewCart.
  ///
  /// In en, this message translates to:
  /// **'View Cart'**
  String get viewCart;

  /// No description provided for @checkoutCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating your order…'**
  String get checkoutCreating;

  /// No description provided for @invoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Invoice'**
  String get invoiceTitle;

  /// No description provided for @invoicePaid.
  ///
  /// In en, this message translates to:
  /// **'PAID'**
  String get invoicePaid;

  /// No description provided for @invoiceUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get invoiceUnpaid;

  /// No description provided for @invoicePending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get invoicePending;

  /// No description provided for @invoiceCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get invoiceCancelled;

  /// No description provided for @invoicePaidVia.
  ///
  /// In en, this message translates to:
  /// **'Paid via {method}'**
  String invoicePaidVia(String method);

  /// No description provided for @invoiceSelectPayment.
  ///
  /// In en, this message translates to:
  /// **'Select Payment Method'**
  String get invoiceSelectPayment;

  /// No description provided for @invoiceItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get invoiceItems;

  /// No description provided for @invoiceOrderNum.
  ///
  /// In en, this message translates to:
  /// **'Order'**
  String get invoiceOrderNum;

  /// No description provided for @invoiceNewOrder.
  ///
  /// In en, this message translates to:
  /// **'New Order'**
  String get invoiceNewOrder;

  /// No description provided for @payConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm Payment'**
  String get payConfirm;

  /// No description provided for @payWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for payment confirmation…'**
  String get payWaiting;

  /// No description provided for @payCheckNow.
  ///
  /// In en, this message translates to:
  /// **'I\'ve paid — Check Now'**
  String get payCheckNow;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @perUnit.
  ///
  /// In en, this message translates to:
  /// **'per unit'**
  String get perUnit;

  /// No description provided for @priceInclVat.
  ///
  /// In en, this message translates to:
  /// **'incl. VAT'**
  String get priceInclVat;

  /// No description provided for @priceExclVat.
  ///
  /// In en, this message translates to:
  /// **'excl. VAT'**
  String get priceExclVat;

  /// No description provided for @kioskIdleTitle.
  ///
  /// In en, this message translates to:
  /// **'Are you still there?'**
  String get kioskIdleTitle;

  /// No description provided for @kioskIdleBeforeBody.
  ///
  /// In en, this message translates to:
  /// **'Your session will reset in {seconds} seconds.'**
  String kioskIdleBeforeBody(int seconds);

  /// No description provided for @kioskIdleAfterBody.
  ///
  /// In en, this message translates to:
  /// **'This screen will close in {seconds} seconds.'**
  String kioskIdleAfterBody(int seconds);

  /// No description provided for @kioskIdleContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get kioskIdleContinue;

  /// No description provided for @kioskIdleNewOrder.
  ///
  /// In en, this message translates to:
  /// **'Start New Order'**
  String get kioskIdleNewOrder;

  /// No description provided for @kioskPaidTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment Received'**
  String get kioskPaidTitle;

  /// No description provided for @kioskPaidScanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan to open your e-invoice'**
  String get kioskPaidScanHint;

  /// No description provided for @kioskPaidClosingIn.
  ///
  /// In en, this message translates to:
  /// **'Screen closes in {seconds} s'**
  String kioskPaidClosingIn(int seconds);

  /// No description provided for @kioskPaidResetTimer.
  ///
  /// In en, this message translates to:
  /// **'Give me more time'**
  String get kioskPaidResetTimer;

  /// No description provided for @kioskPaidNewOrder.
  ///
  /// In en, this message translates to:
  /// **'New Order'**
  String get kioskPaidNewOrder;

  /// No description provided for @terminalTitle.
  ///
  /// In en, this message translates to:
  /// **'Card Terminal'**
  String get terminalTitle;

  /// No description provided for @terminalConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to terminal…'**
  String get terminalConnecting;

  /// No description provided for @terminalNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Terminal not connected — check the USB cable.'**
  String get terminalNotConnected;

  /// No description provided for @terminalSwipeCard.
  ///
  /// In en, this message translates to:
  /// **'Tap or swipe your card on the terminal'**
  String get terminalSwipeCard;

  /// No description provided for @terminalPreviousPaymentPending.
  ///
  /// In en, this message translates to:
  /// **'Getting the terminal ready. Please wait {seconds} seconds…'**
  String terminalPreviousPaymentPending(int seconds);

  /// No description provided for @terminalNotReady.
  ///
  /// In en, this message translates to:
  /// **'The card terminal is not ready. Please try again in a moment or ask staff for help.'**
  String get terminalNotReady;

  /// No description provided for @autoRestartMessage.
  ///
  /// In en, this message translates to:
  /// **'Restarting in {seconds} s'**
  String autoRestartMessage(int seconds);

  /// No description provided for @autoRestartNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get autoRestartNotNow;

  /// No description provided for @autoRestartNow.
  ///
  /// In en, this message translates to:
  /// **'Restart now'**
  String get autoRestartNow;

  /// No description provided for @terminalBusyTryLater.
  ///
  /// In en, this message translates to:
  /// **'The card terminal is not ready. Please try again in {seconds} seconds.'**
  String terminalBusyTryLater(int seconds);

  /// No description provided for @terminalSessionStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start session: {error}'**
  String terminalSessionStartFailed(String error);

  /// No description provided for @terminalApprovedNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Approved on the terminal but could not be recorded ({error}) — do not retry, contact support.'**
  String terminalApprovedNotRecorded(String error);

  /// No description provided for @terminalPaymentFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment Failed'**
  String get terminalPaymentFailedTitle;

  /// No description provided for @terminalResultUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment result unknown'**
  String get terminalResultUnknownTitle;

  /// No description provided for @terminalResultUnknown.
  ///
  /// In en, this message translates to:
  /// **'The card terminal did not answer in time. Do not pay again yet — please ask staff to check the terminal first.'**
  String get terminalResultUnknown;

  /// No description provided for @terminalClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get terminalClose;

  /// No description provided for @autoSelectingIn.
  ///
  /// In en, this message translates to:
  /// **'Auto-selecting in {seconds}s — tap to pay now'**
  String autoSelectingIn(int seconds);

  /// No description provided for @invoiceDueLabel.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get invoiceDueLabel;

  /// No description provided for @mobilePaymentScanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan to pay from your phone'**
  String get mobilePaymentScanHint;

  /// No description provided for @mobilePaymentPolling.
  ///
  /// In en, this message translates to:
  /// **'Waiting for payment…'**
  String get mobilePaymentPolling;

  /// No description provided for @qrPayTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan to Pay'**
  String get qrPayTitle;

  /// No description provided for @qrPayInstruction.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code with your phone to complete payment.'**
  String get qrPayInstruction;

  /// No description provided for @qrPayWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for payment…'**
  String get qrPayWaiting;

  /// No description provided for @qrPayExpired.
  ///
  /// In en, this message translates to:
  /// **'Payment link expired'**
  String get qrPayExpired;

  /// No description provided for @qrPayExpiredBody.
  ///
  /// In en, this message translates to:
  /// **'The QR code has expired. Please go back and try again.'**
  String get qrPayExpiredBody;

  /// No description provided for @qrPayCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get qrPayCancel;

  /// No description provided for @qrPayGoBack.
  ///
  /// In en, this message translates to:
  /// **'Go Back'**
  String get qrPayGoBack;

  /// No description provided for @qrNeedsConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get qrNeedsConnectionTitle;

  /// No description provided for @qrNeedsConnectionBody.
  ///
  /// In en, this message translates to:
  /// **'This payment method needs the internet. Check the connection and try again, or choose another payment method.'**
  String get qrNeedsConnectionBody;

  /// No description provided for @qrOrderRefusedBody.
  ///
  /// In en, this message translates to:
  /// **'The order could not be sent to the server. Please choose another payment method or ask staff.'**
  String get qrOrderRefusedBody;

  /// No description provided for @qrPayCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel this payment and go back?'**
  String get qrPayCancelConfirm;

  /// No description provided for @qrPayCancelContinue.
  ///
  /// In en, this message translates to:
  /// **'Keep Waiting'**
  String get qrPayCancelContinue;

  /// No description provided for @qrPayExpiresIn.
  ///
  /// In en, this message translates to:
  /// **'Expires in {minutes}:{seconds}'**
  String qrPayExpiresIn(String minutes, String seconds);

  /// No description provided for @serverSwitchTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch server?'**
  String get serverSwitchTitle;

  /// No description provided for @serverSwitchLoseTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsent sales will be lost'**
  String get serverSwitchLoseTitle;

  /// No description provided for @serverSwitchLoseSales.
  ///
  /// In en, this message translates to:
  /// **'Sales not sent to the current server: {count}. Switching deletes them permanently. They can\'t be recovered.'**
  String serverSwitchLoseSales(int count);

  /// No description provided for @serverSwitchBody.
  ///
  /// In en, this message translates to:
  /// **'Switching deletes all data downloaded from the current server: products, categories, images, payment methods, the landing page and the server settings, plus any cart in progress. Everything downloads again from the new server. The app restarts after the switch.'**
  String get serverSwitchBody;

  /// No description provided for @serverSwitchConfirm.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get serverSwitchConfirm;

  /// No description provided for @serverSwitchDeleteAndSwitch.
  ///
  /// In en, this message translates to:
  /// **'Delete and switch'**
  String get serverSwitchDeleteAndSwitch;

  /// No description provided for @couponSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a coupon'**
  String get couponSheetTitle;

  /// No description provided for @couponCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Coupon code'**
  String get couponCodeHint;

  /// No description provided for @couponApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get couponApply;

  /// No description provided for @couponButtonTooltip.
  ///
  /// In en, this message translates to:
  /// **'Coupon'**
  String get couponButtonTooltip;

  /// No description provided for @clearCartTooltip.
  ///
  /// In en, this message translates to:
  /// **'Cancel the order'**
  String get clearCartTooltip;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
