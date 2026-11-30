import 'package:flutter/material.dart';

/// App localization support for English and Arabic
class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  /// Context-free lookup for the `ChangeNotifier` states, which build
  /// notification text outside the widget tree.
  static AppLocalizations forLanguage(String languageCode) =>
      AppLocalizations(Locale(languageCode));

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<Locale> supportedLocales = [
    Locale('en'),
    Locale('ar'),
  ];

  // Check if current locale is RTL
  bool get isRtl => locale.languageCode == 'ar';

  // Get all translations based on locale
  Map<String, String> get _localizedStrings {
    switch (locale.languageCode) {
      case 'ar':
        return _arabicStrings;
      case 'en':
      default:
        return _englishStrings;
    }
  }

  String _translate(String key) {
    return _localizedStrings[key] ?? key;
  }

  // ==================== APP GENERAL ====================
  String get appName => _translate('app_name');
  String get appTagline => _translate('app_tagline');
  String get emergencyService => _translate('emergency_service');
  String get location => _translate('location');
  String get changeLanguage => _translate('change_language');
  String get moreOptions => _translate('more_options');

  // ==================== HOME SCREEN ====================
  String get iNeedHelp => _translate('i_need_help');
  String get requestTowingService => _translate('request_towing_service');
  String get imAProvider => _translate('im_a_provider');
  String get manageMyService => _translate('manage_my_service');
  String get registerNewService => _translate('register_new_service');
  String get accessMyService => _translate('access_my_service');
  String get loginWithPhone => _translate('login_with_phone');
  String get providerOptions => _translate('provider_options');
  String get chooseHowToContinue => _translate('choose_how_to_continue');

  // ==================== PROVIDER LOGIN ====================
  String get providerLogin => _translate('provider_login');
  String get enterPhoneNumber => _translate('enter_phone_number');
  String get phoneNumber => _translate('phone_number');
  String get login => _translate('login');
  String get or => _translate('or');
  String get noAccountFound => _translate('no_account_found');
  String get loginFailed => _translate('login_failed');
  String get useRegisteredPhone => _translate('use_registered_phone');

  // ==================== PROVIDER REGISTRATION ====================
  String get registerYourService => _translate('register_your_service');
  String get joinSaaed => _translate('join_saaed');
  String get registerAndReceiveJobs => _translate('register_and_receive_jobs');
  String get personalInfo => _translate('personal_info');
  String get fullName => _translate('full_name');
  String get enterFullName => _translate('enter_full_name');
  String get vehicleInfo => _translate('vehicle_info');
  String get vehicleType => _translate('vehicle_type');
  String get vehiclePlate => _translate('vehicle_plate');
  String get serviceRadius => _translate('service_radius');
  String get yourCurrentLocation => _translate('your_current_location');
  String get gettingLocation => _translate('getting_location');
  String get registerMyService => _translate('register_my_service');
  String get agreeToTerms => _translate('agree_to_terms');
  String get registrationFailed => _translate('registration_failed');

  // ==================== SERVICE TYPES ====================
  String get serviceTowing => _translate('service_towing');
  String get serviceFlatTire => _translate('service_flat_tire');
  String get serviceFuel => _translate('service_fuel');
  String get serviceJumpStart => _translate('service_jump_start');

  // ==================== VEHICLE TYPES ====================
  String get flatbed => _translate('flatbed');
  String get towTruck => _translate('tow_truck');
  String get crane => _translate('crane');
  String get recovery => _translate('recovery');

  // ==================== PROVIDER DASHBOARD ====================
  String get providerDashboard => _translate('provider_dashboard');
  String get online => _translate('online');
  String get offline => _translate('offline');
  String get goOnline => _translate('go_online');
  String get goOffline => _translate('go_offline');
  String get incomingRequests => _translate('incoming_requests');
  String get noRequestsYet => _translate('no_requests_yet');
  String get waitingForCustomers => _translate('waiting_for_customers');
  String get makeOnlineToReceive => _translate('make_online_to_receive');
  String get youreOffline => _translate('youre_offline');
  String get toggleToReceiveRequests => _translate('toggle_to_receive_requests');
  String get rating => _translate('rating');
  String get jobs => _translate('jobs');
  String get kmRadius => _translate('km_radius');
  String get acceptJob => _translate('accept_job');
  String get requestAccepted => _translate('request_accepted');

  // ==================== ACTIVE JOB ====================
  String get pickupLocation => _translate('pickup_location');
  String get customerLocation => _translate('customer_location');
  String get iveArrived => _translate('ive_arrived');
  String get tapWhenArrived => _translate('tap_when_arrived');
  String get onDuty => _translate('on_duty');
  String get startTowing => _translate('start_towing');
  String get tapWhenStart => _translate('tap_when_start');
  String get startService => _translate('start_service');
  String get finish => _translate('finish');
  String get finishJob => _translate('finish_job');
  String get finishService => _translate('finish_service');
  String get providerArrivedMeet => _translate('provider_arrived_meet');
  String get arrivedAtCustomer => _translate('arrived_at_customer');
  String get serviceInProgress => _translate('service_in_progress');
  String get chooseServiceType => _translate('choose_service_type');
  String get onSiteAssistance => _translate('on_site_assistance');
  String get towToDestination => _translate('tow_to_destination');
  String get setDestination => _translate('set_destination');
  String get openNavigation => _translate('open_navigation');
  String get serviceDuration => _translate('service_duration');
  String get rateService => _translate('rate_service');
  String get howWasService => _translate('how_was_service');
  String get submitRating => _translate('submit_rating');
  String get skip => _translate('skip');
  String get thanksForRating => _translate('thanks_for_rating');
  String get newProvider => _translate('new_provider');
  String get completeJob => _translate('complete_job');
  String get tapWhenComplete => _translate('tap_when_complete');
  String get jobCompleted => _translate('job_completed');
  String get backToDashboard => _translate('back_to_dashboard');
  String get navigate => _translate('navigate');
  String get completeJobQuestion => _translate('complete_job_question');
  String get confirmComplete => _translate('confirm_complete');
  String get notYet => _translate('not_yet');
  String get yesComplete => _translate('yes_complete');

  // ==================== CANCELLATION ====================
  String get requestCancelled => _translate('request_cancelled');
  String get customerCancelled => _translate('customer_cancelled');
  String get updateLocationQuestion => _translate('update_location_question');
  String get updateLocationDesc => _translate('update_location_desc');
  String get keepOldLocation => _translate('keep_old_location');
  String get updateLocation => _translate('update_location');
  String get locationUpdated => _translate('location_updated');

  // ==================== REQUESTER - LOCATION ====================
  String get whereIsYourCar => _translate('where_is_your_car');
  String get selectPickupLocation => _translate('select_pickup_location');
  String get useMyCurrentLocation => _translate('use_my_current_location');
  String get pickLocationOnMap => _translate('pick_location_on_map');
  String get tapOnMapToSelect => _translate('tap_on_map_to_select');
  String get latitude => _translate('latitude');
  String get longitude => _translate('longitude');
  String get confirmLocation => _translate('confirm_location');

  // ==================== REQUESTER - DETAILS ====================
  String get requestDetails => _translate('request_details');
  String get whatTypeOfVehicle => _translate('what_type_of_vehicle');
  String get vehicleDescription => _translate('vehicle_description');
  String get whatsTheProblem => _translate('whats_the_problem');
  String get additionalDetails => _translate('additional_details');
  String get requestTowingNow => _translate('request_towing_now');
  String get skipDetails => _translate('skip_details');
  String get changeLocation => _translate('change_location');

  // ==================== VEHICLE TYPES (REQUESTER) ====================
  String get sedan => _translate('sedan');
  String get suv => _translate('suv');
  String get van => _translate('van');
  String get sportsCar => _translate('sports_car');
  String get pickupTruck => _translate('pickup_truck');
  String get motorcycle => _translate('motorcycle');

  // ==================== PROBLEMS ====================
  String get flatTire => _translate('flat_tire');
  String get engineWontStart => _translate('engine_wont_start');
  String get accident => _translate('accident');
  String get outOfFuel => _translate('out_of_fuel');
  String get batteryDead => _translate('battery_dead');
  String get lockedOut => _translate('locked_out');
  String get overheated => _translate('overheated');
  String get other => _translate('other');

  // ==================== TRACKING ====================
  String get yourLocation => _translate('your_location');
  String get requestTowing => _translate('request_towing');
  String get cashPayment => _translate('cash_payment');
  String get searching => _translate('searching');
  String get waitingForResponse => _translate('waiting_for_response');
  String get helpIsOnTheWay => _translate('help_is_on_the_way');
  String get providerArrived => _translate('provider_arrived');
  String get towingInProgress => _translate('towing_in_progress');
  String get completed => _translate('completed');
  String get cancelled => _translate('cancelled');
  String get waitingForProvider => _translate('waiting_for_provider');
  String get requestSentToProviders => _translate('request_sent_to_providers');
  String get tapRefreshToCheck => _translate('tap_refresh_to_check');
  String get cancelRequest => _translate('cancel_request');
  String get confirmPickup => _translate('confirm_pickup');
  String get serviceCompleted => _translate('service_completed');
  String get thankYou => _translate('thank_you');
  String get done => _translate('done');
  String get goBack => _translate('go_back');
  String get cancelRequestQuestion => _translate('cancel_request_question');
  String get cancelRequestWarning => _translate('cancel_request_warning');
  String get noKeep => _translate('no_keep');
  String get yesCancel => _translate('yes_cancel');
  String get findingProvider => _translate('finding_provider');
  String get pleaseWait => _translate('please_wait');
  String get calling => _translate('calling');
  String get copy => _translate('copy');

  // ==================== ROUTE INFO ====================
  String get distance => _translate('distance');
  String get eta => _translate('eta');
  String get min => _translate('min');
  String get km => _translate('km');

  // ==================== OTP / AUTH ====================
  String get verifyPhone => _translate('verify_phone');
  String get enterOtp => _translate('enter_otp');
  String get otpSentTo => _translate('otp_sent_to');
  String get resendCode => _translate('resend_code');
  String get verify => _translate('verify');
  String get sendCode => _translate('send_code');
  String get invalidCode => _translate('invalid_code');
  String get sendingCode => _translate('sending_code');
  String get devCodeHint => _translate('dev_code_hint');
  String get logout => _translate('logout');

  // ==================== PROVIDER SETTINGS ====================
  String get settings => _translate('settings');
  String get editProfile => _translate('edit_profile');
  String get saveChanges => _translate('save_changes');
  String get profileUpdated => _translate('profile_updated');
  String get profileUpdateFailed => _translate('profile_update_failed');
  String get contactProvider => _translate('contact_provider');

  // ==================== ERRORS ====================
  String get error => _translate('error');
  String get retry => _translate('retry');
  String get noConnection => _translate('no_connection');
  String get unableToGetLocation => _translate('unable_to_get_location');
  String get pleaseEnterName => _translate('please_enter_name');
  String get pleaseEnterPhone => _translate('please_enter_phone');
  String get pleaseEnterValidPhone => _translate('please_enter_valid_phone');
  String get pleaseEnterPlate => _translate('please_enter_plate');
  String get pleaseEnterRadius => _translate('please_enter_radius');
  String get pleaseEnterValidRadius => _translate('please_enter_valid_radius');

  // ==================== SERVICES & MUTUAL ACCEPT ====================
  String get selectService => _translate('select_service');
  String get serviceYouNeed => _translate('service_you_need');
  String get offeredServices => _translate('offered_services');
  String get requestHelpNow => _translate('request_help_now');
  String get whereNeedHelp => _translate('where_need_help');
  String get estArrival => _translate('est_arrival');
  String get saveConfiguration => _translate('save_configuration');
  String get availableForDispatch => _translate('available_for_dispatch');
  String get providerSetup => _translate('provider_setup');
  String get providerSetupDesc => _translate('provider_setup_desc');
  String get providerWantsToHelp => _translate('provider_wants_to_help');
  String get acceptStart => _translate('accept_start');
  String get declineFindAnother => _translate('decline_find_another');
  String get waitingForCustomerConfirm =>
      _translate('waiting_for_customer_confirm');
  String get finishJobFirst => _translate('finish_job_first');
  String get activity => _translate('activity');
  String get noActivityYet => _translate('no_activity_yet');
  String get activeJob => _translate('active_job');
  String get enterPhoneTitle => _translate('enter_phone_title');
  String get otpSubtitle => _translate('otp_subtitle');
  String get sendOtp => _translate('send_otp');
  String get termsAgree => _translate('terms_agree');
  String get emergency => _translate('emergency');

  // ==================== ENHANCEMENTS V2 ====================
  String get activeRequestBanner => _translate('active_request_banner');
  String get resume => _translate('resume');
  String get whereIsYourCarSubtitle => _translate('where_is_your_car_subtitle');
  String get vehicleBeingTowed => _translate('vehicle_being_towed');
  String get greatWorkNextJob => _translate('great_work_next_job');
  String get estimatedFare => _translate('estimated_fare');
  String get finalFare => _translate('final_fare');
  String get fare => _translate('fare');
  String get scheduleForLater => _translate('schedule_for_later');
  String get scheduledFor => _translate('scheduled_for');
  String get asap => _translate('asap');
  String get selectDatetime => _translate('select_datetime');
  String get requestScheduled => _translate('request_scheduled');
  String get statusScheduled => _translate('status_scheduled');
  String get statusInProgress => _translate('status_in_progress');
  String get pickDropoff => _translate('pick_dropoff');
  String get dropoffLocation => _translate('dropoff_location');
  String get dropoffOptional => _translate('dropoff_optional');
  String get pickup => _translate('pickup');
  String get dropoff => _translate('dropoff');
  String get addPhoto => _translate('add_photo');
  String get changePhoto => _translate('change_photo');
  String get photoOfVehicle => _translate('photo_of_vehicle');
  String get chat => _translate('chat');
  String get chatWithProvider => _translate('chat_with_provider');
  String get chatWithCustomer => _translate('chat_with_customer');
  String get typeMessage => _translate('type_message');
  String get send => _translate('send');
  String get noMessagesYet => _translate('no_messages_yet');
  String get earnings => _translate('earnings');
  String get earningsToday => _translate('earnings_today');
  String get earningsWeek => _translate('earnings_week');
  String get earningsTotal => _translate('earnings_total');
  String get jobsToday => _translate('jobs_today');
  String get jobsWeek => _translate('jobs_week');
  String get jobsTotal => _translate('jobs_total');
  String get verified => _translate('verified');
  String get verificationPending => _translate('verification_pending');
  String get awaitingApprovalTitle => _translate('awaiting_approval_title');
  String get awaitingApprovalMessage => _translate('awaiting_approval_message');
  String get checkApprovalStatus => _translate('check_approval_status');
  String get registrationPendingApproval =>
      _translate('registration_pending_approval');
  String get rateCustomer => _translate('rate_customer');
  String get rateCustomerPrompt => _translate('rate_customer_prompt');
  String get searchTimeoutTitle => _translate('search_timeout_title');
  String get searchTimeoutMessage => _translate('search_timeout_message');
  String get keepWaiting => _translate('keep_waiting');
  String get locationPermissionTitle => _translate('location_permission_title');
  String get locationPermissionMessage =>
      _translate('location_permission_message');
  String get openSettings => _translate('open_settings');
  String get historyError => _translate('history_error');
  String get theme => _translate('theme');
  String get themeSystem => _translate('theme_system');
  String get themeLight => _translate('theme_light');
  String get themeDark => _translate('theme_dark');
  String get register => _translate('register');
  String get welcomeRegistered => _translate('welcome_registered');
  String get termsRegistration => _translate('terms_registration');
  String get navigateTo => _translate('navigate_to');
  String get etaLabel => _translate('eta_label');
  String get call => _translate('call');
  String get arrivingInMinutes => _translate('arriving_in_minutes');
  String get minutesShort => _translate('minutes_short');
  String get metersShort => _translate('meters_short');
  String get minimizeMap => _translate('minimize_map');
  String get maximizeMap => _translate('maximize_map');
  String get noProvidersNearby => _translate('no_providers_nearby');
  String get loadMore => _translate('load_more');
  String get service => _translate('service');
  String get omr => _translate('omr');
  String get vehicleHint => _translate('vehicle_hint');
  String get problemHint => _translate('problem_hint');
  String get refreshStatus => _translate('refresh_status');
  String get gallery => _translate('gallery');
  String get camera => _translate('camera');
  String get providerFoundConfirm => _translate('provider_found_confirm');

  // ==================== PRICING ====================
  String get setEstimatedPrice => _translate('set_estimated_price');
  String get updateEstimatedPrice => _translate('update_estimated_price');
  String get priceOmr => _translate('price_omr');
  String get invalidAmount => _translate('invalid_amount');
  String get proposedPrice => _translate('proposed_price');
  String get priceNotSet => _translate('price_not_set');
  String get priceToBeAgreed => _translate('price_to_be_agreed');
  String get save => _translate('save');

  // ==================== TRIP STATES ====================
  String get tripFindingDriver => _translate('trip_finding_driver');
  String get tripDriverOnWay => _translate('trip_driver_on_way');
  String get tripDriverArrived => _translate('trip_driver_arrived');
  String get tripInService => _translate('trip_in_service');
  String get tripCompleted => _translate('trip_completed');

  // ==================== TRIP NOTIFICATION ====================
  String get notifChannelName => _translate('notif_channel_name');
  String get notifChannelDesc => _translate('notif_channel_desc');
  String get notifTapToView => _translate('notif_tap_to_view');
  String get notifFindingDriver => _translate('notif_finding_driver');
  String get notifDriverAssigned => _translate('notif_driver_assigned');
  String get notifDriverOnWay => _translate('notif_driver_on_way');
  String get notifDriverArrived => _translate('notif_driver_arrived');
  String get notifInService => _translate('notif_in_service');
  String get notifJobActive => _translate('notif_job_active');
  String get notifJobAwaitingCustomer =>
      _translate('notif_job_awaiting_customer');

  // ==================== ONE-TAP DISPATCH ====================
  String get helpDriverFindYou => _translate('help_driver_find_you');
  String get helpDriverFindYouSubtitle =>
      _translate('help_driver_find_you_subtitle');
  String get addDetails => _translate('add_details');
  String get detailsSaved => _translate('details_saved');
  String get saveDetails => _translate('save_details');
  String get adjustPin => _translate('adjust_pin');
  String get bookForLater => _translate('book_for_later');
  String get requestingHelp => _translate('requesting_help');
  String get requestFailedRetry => _translate('request_failed_retry');
  String get shareTrip => _translate('share_trip');
  String get driverLabel => _translate('driver_label');
  String get plateLabel => _translate('plate_label');
  String get setPriceToAccept => _translate('set_price_to_accept');
  String get priceRequiredToAccept => _translate('price_required_to_accept');
  String get arrivedAutomatically => _translate('arrived_automatically');
  String get becomeAProvider => _translate('become_a_provider');
  String get optionalLabel => _translate('optional_label');

  // ==================== MY VEHICLES ====================
  String get myVehicles => _translate('my_vehicles');
  String get addVehicle => _translate('add_vehicle');
  String get editVehicle => _translate('edit_vehicle');
  String get plateNumber => _translate('plate_number');
  String get vehicleMake => _translate('vehicle_make');
  String get vehicleModel => _translate('vehicle_model');
  String get vehicleColor => _translate('vehicle_color');
  String get setAsDefault => _translate('set_as_default');
  String get defaultVehicle => _translate('default_vehicle');
  String get noVehiclesYet => _translate('no_vehicles_yet');
  String get deleteVehicle => _translate('delete_vehicle');
  String get confirmDelete => _translate('confirm_delete');

  // ==================== MY INSURANCE ====================
  String get myInsurance => _translate('my_insurance');
  String get addInsurance => _translate('add_insurance');
  String get insuranceProvider => _translate('insurance_provider');
  String get policyNumber => _translate('policy_number');
  String get validUntil => _translate('valid_until');
  String get coveredServices => _translate('covered_services');
  String get noCoverageYet => _translate('no_coverage_yet');
  String get insurerNotListed => _translate('insurer_not_listed');
  String get requestInsurer => _translate('request_insurer');
  String get insurerRequested => _translate('insurer_requested');
  String get removeCoverage => _translate('remove_coverage');

  // ==================== COVERED DISPATCH ====================
  String get useMyInsurance => _translate('use_my_insurance');
  String get payMyself => _translate('pay_myself');
  String get coveredBy => _translate('covered_by');
  String get youPayNothing => _translate('you_pay_nothing');
  String get coveredBadge => _translate('covered_badge');
  String get insuranceJob => _translate('insurance_job');
  String get policyLabel => _translate('policy_label');

  // ==================== NO APPROVED TRUCK ====================
  String get noApprovedProviderTitle => _translate('no_approved_provider_title');
  String get noApprovedProviderMessage =>
      _translate('no_approved_provider_message');
  String get requestPaidInstead => _translate('request_paid_instead');
  String get nearestApprovedAnyway => _translate('nearest_approved_anyway');
  String get longerWaitWarning => _translate('longer_wait_warning');
  String get escalatedBadge => _translate('escalated_badge');
  String get outsideYourZone => _translate('outside_your_zone');

  // ==================== PROVIDER INSURANCE SETUP ====================
  String get approvedInsurers => _translate('approved_insurers');
  String get approvedInsurersHint => _translate('approved_insurers_hint');
  String get selectInsurers => _translate('select_insurers');
  String get amountToInvoice => _translate('amount_to_invoice');
  String get noInsuranceWork => _translate('no_insurance_work');

  // ==================== COVERAGE ERRORS ====================
  String get coverageNotApplicable => _translate('coverage_not_applicable');
  String get payerNotApproved => _translate('payer_not_approved');

  String _fill(String key, Map<String, String> values) {
    var text = _translate(key);
    for (final entry in values.entries) {
      text = text.replaceAll('{${entry.key}}', entry.value);
    }
    return text;
  }

  /// Notification body for an accepted request, e.g. "Ahmed is on the way ·
  /// 6 min away". Falls back to the generic [notifDriverOnWay] without a name.
  String notifDriverOnWayFor({String? driverName, int? etaMinutes}) {
    final name = driverName?.trim();
    final base = (name == null || name.isEmpty)
        ? notifDriverOnWay
        : _fill('notif_driver_on_way_named', {'name': name});
    if (etaMinutes == null || etaMinutes <= 0) return base;
    return '$base · ${_fill('notif_eta_minutes', {'minutes': '$etaMinutes'})}';
  }

  /// Notification body once the provider is on site, e.g. "Ahmed has arrived".
  String notifDriverArrivedFor({String? driverName}) {
    final name = driverName?.trim();
    if (name == null || name.isEmpty) return notifDriverArrived;
    return _fill('notif_driver_arrived_named', {'name': name});
  }

  /// Accept button on the provider's offer card, e.g. "Accept for 12.500 OMR".
  /// [price] is already formatted and includes its currency.
  String acceptWithPrice(String price) =>
      _fill('accept_with_price', {'price': price});

  /// Said on the tracking screen when the customer has stepped away from the
  /// broken-down vehicle, so the two marks on the map are never read as one.
  /// [distance] is already formatted and includes its unit.
  String awayFromVehicle(String distance) =>
      _fill('away_from_vehicle', {'distance': distance});

  /// Body shared through share_plus. [status] is a customer-facing trip state.
  String shareTripMessage({
    required String status,
    String? driverName,
    String? plate,
  }) {
    final buffer = StringBuffer(_fill('share_trip_message', {
      'status': status,
    }));
    final name = driverName?.trim();
    if (name != null && name.isNotEmpty) {
      buffer.write('\n$driverLabel: $name');
    }
    final plateNumber = plate?.trim();
    if (plateNumber != null && plateNumber.isNotEmpty) {
      buffer.write('\n$plateLabel: $plateNumber');
    }
    return buffer.toString();
  }

  /// Backend request status → one of the four customer-facing trip states.
  /// `AwaitingCustomer` is intentionally not a label — it is a decision card —
  /// so it resolves to [tripFindingDriver] if it ever reaches here.
  String tripStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return tripDriverOnWay;
      case 'arrived':
        return tripDriverArrived;
      case 'inprogress':
        return tripInService;
      case 'completed':
        return tripCompleted;
      default:
        return tripFindingDriver;
    }
  }

  // ==================== ENGLISH STRINGS ====================
  static const Map<String, String> _englishStrings = {
    // Services & mutual accept
    'select_service': 'Select Service',
    'service_you_need': 'What service do you need?',
    'offered_services': 'Offered Services',
    'request_help_now': 'Request Help Now',
    'where_need_help': 'Where do you need help?',
    'est_arrival': 'Est. arrival',
    'save_configuration': 'Save Configuration',
    'available_for_dispatch': 'Available for dispatch',
    'provider_setup': 'Provider Setup',
    'provider_setup_desc':
        'Configure your services and start receiving rescue requests.',
    'provider_wants_to_help': 'A nearby provider wants to help you.',
    'accept_start': 'Accept & Start',
    'decline_find_another': 'Decline — find another',
    'waiting_for_customer_confirm': 'Waiting for the customer to confirm…',
    'finish_job_first': 'Finish or cancel the current job first.',
    'activity': 'Activity',
    'no_activity_yet': 'No activity yet',
    'active_job': 'Active Job',
    'enter_phone_title': 'Enter Phone Number',
    'otp_subtitle': "We'll send a one-time password to verify your account.",
    'send_otp': 'Send OTP',
    'terms_agree':
        'By continuing, you agree to our Terms of Service and Privacy Policy.',
    'emergency': 'EMERGENCY',

    // App General
    'change_language': 'Change language',
    'more_options': 'More options',
    'app_name': 'SAAED',
    'app_tagline': 'Emergency Towing Service',
    'emergency_service': '24/7 Emergency Service',
    'location': 'Muscat, Oman',

    // Home Screen
    'i_need_help': 'I Need Help',
    'request_towing_service': 'Request towing service for my vehicle',
    'im_a_provider': "I'm a Provider",
    'manage_my_service': 'Manage my towing service availability',
    'register_new_service': 'Register New Service',
    'access_my_service': 'Access My Service',
    'login_with_phone': 'Login with your phone number',
    'provider_options': 'Provider Options',
    'choose_how_to_continue': 'Choose how you want to continue',

    // Provider Login
    'provider_login': 'Provider Login',
    'enter_phone_number': 'Enter your registered phone number',
    'phone_number': 'Phone Number',
    'login': 'Login',
    'or': 'OR',
    'no_account_found': 'No account found with this phone number.\nPlease register first.',
    'login_failed': 'Login failed. Please check your connection and try again.',
    'use_registered_phone': 'Use the same phone number you registered with to access your account.',

    // Provider Registration
    'register_your_service': 'Register Your Service',
    'join_saaed': 'Join Saaed',
    'register_and_receive_jobs': 'Register your towing service and start receiving job requests',
    'personal_info': 'Personal Information',
    'full_name': 'Full Name',
    'enter_full_name': 'Enter your full name',
    'vehicle_info': 'Vehicle Information',
    'vehicle_type': 'Vehicle Type',
    'vehicle_plate': 'Vehicle Plate',
    'service_radius': 'Service Radius (km)',
    'your_current_location': 'Your Current Location',
    'getting_location': 'Getting location...',
    'register_my_service': 'Register My Service',
    'agree_to_terms': 'By registering, you agree to our Terms of Service',
    'registration_failed': 'Registration failed',

    // Service Types
    'service_towing': 'Towing',
    'service_flat_tire': 'Flat Tire',
    'service_fuel': 'Fuel',
    'service_jump_start': 'Jump Start',

    // Vehicle Types
    'flatbed': 'Flatbed',
    'tow_truck': 'Tow Truck',
    'crane': 'Crane',
    'recovery': 'Recovery',

    // Provider Dashboard
    'provider_dashboard': 'Provider Dashboard',
    'online': 'Online',
    'offline': 'Offline',
    'go_online': 'Go Online',
    'go_offline': 'Go Offline',
    'incoming_requests': 'Incoming Requests',
    'no_requests_yet': 'No requests yet',
    'waiting_for_customers': 'Waiting for customers to request towing service.\nMake sure you are ONLINE (green toggle above).',
    'make_online_to_receive': 'Go online to receive requests',
    'youre_offline': "You're Offline",
    'toggle_to_receive_requests': 'Toggle your status to start receiving requests',
    'rating': 'Rating',
    'jobs': 'Jobs',
    'km_radius': 'km Radius',
    'accept_job': 'Accept Job',
    'request_accepted': 'Request accepted! Navigating to job...',

    // Active Job
    'pickup_location': 'Pickup Location',
    'customer_location': 'Customer Location',
    'ive_arrived': "I've Arrived",
    'tap_when_arrived': 'Tap when you reach the customer',
    'on_duty': 'On Duty',
    'start_towing': 'Start Towing',
    'tap_when_start': 'Tap when you start towing the vehicle',
    'start_service': 'Start Service',
    'finish': 'Finish',
    'finish_job': 'Finish Job',
    'finish_service': 'Finish Service',
    'provider_arrived_meet': 'Your provider has arrived. Please meet them at your vehicle.',
    'arrived_at_customer': 'You have arrived. Assist the customer, then tap Finish Service.',
    'service_in_progress': 'Service in Progress',
    'choose_service_type': 'What kind of service?',
    'on_site_assistance': 'On-site assistance',
    'tow_to_destination': 'Tow to destination',
    'set_destination': 'Set destination',
    'open_navigation': 'Open navigation',
    'service_duration': 'Service time',
    'rate_service': 'Rate your service',
    'how_was_service': 'How was your experience?',
    'submit_rating': 'Submit',
    'skip': 'Skip',
    'thanks_for_rating': 'Thank you for your feedback!',
    'new_provider': 'New',
    'complete_job': 'Complete Job',
    'tap_when_complete': 'Tap when the job is complete and payment received',
    'job_completed': 'Job Completed!',
    'back_to_dashboard': 'Back to Dashboard',
    'navigate': 'Navigate',
    'complete_job_question': 'Complete Job?',
    'confirm_complete': 'Please confirm that you have:\n• Completed the towing service\n• Received payment from the customer',
    'not_yet': 'Not Yet',
    'yes_complete': 'Yes, Complete',

    // Cancellation
    'request_cancelled': 'Request Cancelled',
    'customer_cancelled': 'The customer has cancelled this request.',
    'update_location_question': 'Update Your Location?',
    'update_location_desc': 'You may be at a different location now.\n\nWould you like to update your current location for new jobs?',
    'keep_old_location': 'Keep Old Location',
    'update_location': 'Update Location',
    'location_updated': 'Location updated successfully!',

    // Requester - Location
    'where_is_your_car': 'Where is your car?',
    'select_pickup_location': 'Select the location where your vehicle needs to be picked up',
    'use_my_current_location': 'Use my current location',
    'pick_location_on_map': 'Pick location on map',
    'tap_on_map_to_select': 'Tap on the map to select',
    'latitude': 'Latitude',
    'longitude': 'Longitude',
    'confirm_location': 'Confirm Location',

    // Requester - Details
    'request_details': 'Request Details',
    'what_type_of_vehicle': 'What type of vehicle?',
    'vehicle_description': 'Vehicle Description (optional)',
    'whats_the_problem': "What's the problem?",
    'additional_details': 'Additional Details',
    'request_towing_now': 'Request Towing Now',
    'skip_details': 'Skip details and request now',
    'change_location': 'Change location',

    // Vehicle Types (Requester)
    'sedan': 'Sedan',
    'suv': 'SUV',
    'van': 'Van',
    'sports_car': 'Sports Car',
    'pickup_truck': 'Pickup Truck',
    'motorcycle': 'Motorcycle',

    // Problems
    'flat_tire': 'Flat tire',
    'engine_wont_start': "Engine won't start",
    'accident': 'Accident/Collision',
    'out_of_fuel': 'Out of fuel',
    'battery_dead': 'Battery dead',
    'locked_out': 'Locked out',
    'overheated': 'Overheated',
    'other': 'Other',

    // Tracking
    'your_location': 'Your Location',
    'request_towing': 'Request Towing',
    'cash_payment': 'Cash payment to the driver',
    'searching': 'Searching...',
    'waiting_for_response': 'Waiting for Response',
    'help_is_on_the_way': 'Help is on the way!',
    'provider_arrived': 'Provider Arrived',
    'towing_in_progress': 'Towing in Progress',
    'completed': 'Completed',
    'cancelled': 'Cancelled',
    'waiting_for_provider': 'Waiting for a provider to accept',
    'request_sent_to_providers': 'Your request has been sent to nearby tow truck operators.\nYou will be notified when someone accepts.',
    'tap_refresh_to_check': 'Tap refresh to check for updates',
    'cancel_request': 'Cancel Request',
    'confirm_pickup': 'Confirm Pickup',
    'service_completed': 'Service Completed!',
    'thank_you': 'Thank you for using Saaed',
    'done': 'Done',
    'go_back': 'Go Back',
    'cancel_request_question': 'Cancel Request?',
    'cancel_request_warning': 'Are you sure you want to cancel this request? If a provider is already on the way, please contact them directly.',
    'no_keep': 'No, Keep',
    'yes_cancel': 'Yes, Cancel',
    'finding_provider': 'Finding nearest available provider...',
    'please_wait': 'Please wait, this may take a moment',
    'calling': 'Calling',
    'copy': 'Copy',

    // Route Info
    'distance': 'distance',
    'eta': 'ETA',
    'min': 'min',
    'km': 'km',

    // OTP / Auth
    'verify_phone': 'Verify your phone',
    'enter_otp': 'Enter the 4-digit code',
    'otp_sent_to': 'We sent a code to',
    'resend_code': 'Resend code',
    'verify': 'Verify',
    'send_code': 'Send Code',
    'invalid_code': 'Invalid or expired code',
    'sending_code': 'Sending code...',
    'dev_code_hint': 'Development code: 1234',
    'logout': 'Log out',

    // Provider Settings
    'settings': 'Settings',
    'edit_profile': 'Edit Profile',
    'save_changes': 'Save Changes',
    'profile_updated': 'Profile updated',
    'profile_update_failed': 'Could not save changes. Try again.',
    'contact_provider': 'Contact provider',

    // Errors
    'error': 'Error',
    'retry': 'Retry',
    'no_connection': 'No connection',
    'unable_to_get_location': 'Unable to get your location. Please try again.',
    'please_enter_name': 'Please enter your name',
    'please_enter_phone': 'Please enter your phone number',
    'please_enter_valid_phone': 'Please enter a valid phone number',
    'please_enter_plate': 'Please enter your vehicle plate',
    'please_enter_radius': 'Please enter service radius',
    'please_enter_valid_radius': 'Please enter a valid radius',

    // Enhancements V2
    'active_request_banner': 'You have an active request',
    'resume': 'Resume',
    'where_is_your_car_subtitle': 'Set the pickup point so help can find you',
    'vehicle_being_towed': 'Your vehicle is being towed',
    'great_work_next_job': 'Great work! Ready for the next job.',
    'estimated_fare': 'Estimated fare',
    'final_fare': 'Final fare',
    'fare': 'Fare',
    'schedule_for_later': 'Schedule for later',
    'scheduled_for': 'Scheduled for',
    'asap': 'ASAP',
    'select_datetime': 'Select date & time',
    'request_scheduled': 'Your request has been scheduled',
    'status_scheduled': 'Scheduled',
    'status_in_progress': 'Service in Progress',
    'pick_dropoff': 'Pick drop-off location',
    'dropoff_location': 'Drop-off location',
    'dropoff_optional': 'Drop-off (optional)',
    'pickup': 'Pickup',
    'dropoff': 'Drop-off',
    'add_photo': 'Add photo',
    'change_photo': 'Change photo',
    'photo_of_vehicle': 'Photo of your vehicle',
    'chat': 'Chat',
    'chat_with_provider': 'Chat with provider',
    'chat_with_customer': 'Chat with customer',
    'type_message': 'Type a message…',
    'send': 'Send',
    'no_messages_yet': 'No messages yet',
    'earnings': 'Earnings',
    'earnings_today': 'Earnings today',
    'earnings_week': 'Earnings this week',
    'earnings_total': 'Total earnings',
    'jobs_today': 'Jobs today',
    'jobs_week': 'Jobs this week',
    'jobs_total': 'Total jobs',
    'verified': 'Verified',
    'verification_pending': 'Verification pending',
    'awaiting_approval_title': 'Awaiting admin approval',
    'awaiting_approval_message':
        'An administrator must approve your account before you can go online and receive jobs.',
    'check_approval_status': 'Check approval status',
    'registration_pending_approval':
        'Registration received — an administrator will review and approve your account.',
    'rate_customer': 'Rate customer',
    'rate_customer_prompt': 'How was this customer?',
    'search_timeout_title': 'Still searching',
    'search_timeout_message':
        'No provider has accepted yet. You can keep waiting or cancel the request.',
    'keep_waiting': 'Keep waiting',
    'location_permission_title': 'Location needed',
    'location_permission_message':
        'Saaed needs your location to find nearby providers. Please allow location access in settings.',
    'open_settings': 'Open settings',
    'history_error': 'Could not load history',
    'theme': 'Theme',
    'theme_system': 'System',
    'theme_light': 'Light',
    'theme_dark': 'Dark',
    'register': 'Register',
    'welcome_registered': 'Welcome aboard! Your service is registered.',
    'terms_registration':
        'By registering, you agree to our Terms of Service and Privacy Policy.',
    'navigate_to': 'Navigate to',
    'eta_label': 'ETA',
    'call': 'Call',
    'arriving_in_minutes': 'Arriving in',
    'minutes_short': 'min',
    'meters_short': 'm',
    'away_from_vehicle': "You're about {distance} from your vehicle",
    'minimize_map': 'Minimize map',
    'maximize_map': 'Maximize map',
    'no_providers_nearby': 'No providers nearby right now',
    'load_more': 'Load more',
    'service': 'Service',
    'omr': 'OMR',
    'vehicle_hint': 'e.g., White Toyota Camry 2020',
    'problem_hint': 'Describe the problem (optional)',
    'refresh_status': 'Refresh status',
    'gallery': 'Gallery',
    'camera': 'Camera',
    'provider_found_confirm': 'Provider found — confirm?',

    // Pricing
    'set_estimated_price': 'Set estimated price',
    'update_estimated_price': 'Update estimated price',
    'price_omr': 'Price (OMR)',
    'invalid_amount': 'Enter a valid amount',
    'proposed_price': 'Proposed price',
    'price_not_set': 'Price not agreed yet',
    'price_to_be_agreed':
        'The price is agreed with your provider in chat after they accept.',
    'save': 'Save',

    // Trip states
    'trip_finding_driver': 'Finding you a driver',
    'trip_driver_on_way': 'Your driver is on the way',
    'trip_driver_arrived': 'Your driver has arrived',
    'trip_in_service': 'Service in progress',
    'trip_completed': 'Service complete',

    // Trip notification
    'notif_channel_name': 'Trip updates',
    'notif_channel_desc': 'Live updates about your roadside assistance.',
    'notif_tap_to_view': 'Tap to view',
    'notif_finding_driver': 'Finding you a driver…',
    'notif_driver_assigned': 'A driver is waiting for your confirmation',
    'notif_driver_on_way': 'Your driver is on the way',
    'notif_driver_on_way_named': '{name} is on the way',
    'notif_driver_arrived': 'Your driver has arrived',
    'notif_driver_arrived_named': '{name} has arrived',
    'notif_eta_minutes': '{minutes} min away',
    'notif_in_service': 'Service in progress',
    'notif_job_active': 'You have an active job',
    'notif_job_awaiting_customer': 'Waiting for the customer to confirm',

    // One-tap dispatch
    'help_driver_find_you': 'Help your driver find you',
    'help_driver_find_you_subtitle':
        'Add your vehicle and the problem while you wait.',
    'add_details': 'Add details',
    'details_saved': 'Details saved',
    'save_details': 'Save details',
    'adjust_pin': 'Adjust pin',
    'book_for_later': 'Book for later',
    'requesting_help': 'Requesting help…',
    'request_failed_retry': "Couldn't send your request. Try again.",
    'share_trip': 'Share trip',
    'share_trip_message':
        "I'm getting roadside assistance with Saaed. Status: {status}",
    'driver_label': 'Driver',
    'plate_label': 'Plate',
    'accept_with_price': 'Accept for {price}',
    'set_price_to_accept': 'Set your price to accept',
    'price_required_to_accept': 'Enter a price between 0.500 and 500 OMR',
    'arrived_automatically': 'Marked as arrived automatically',
    'become_a_provider': 'Become a provider',
    'optional_label': 'Optional',

    // My vehicles
    'my_vehicles': 'My Vehicles',
    'add_vehicle': 'Add Vehicle',
    'edit_vehicle': 'Edit Vehicle',
    'plate_number': 'Plate Number',
    'vehicle_make': 'Make',
    'vehicle_model': 'Model',
    'vehicle_color': 'Colour',
    'set_as_default': 'Set as default',
    'default_vehicle': 'Default',
    'no_vehicles_yet': 'No vehicles saved yet',
    'delete_vehicle': 'Delete vehicle',
    'confirm_delete': 'Are you sure you want to delete this?',

    // My insurance
    'my_insurance': 'My Insurance',
    'add_insurance': 'Add Insurance',
    'insurance_provider': 'Insurance Provider',
    'policy_number': 'Policy Number',
    'valid_until': 'Valid Until',
    'covered_services': 'Covered Services',
    'no_coverage_yet': 'No insurance added yet',
    'insurer_not_listed': "Can't find your insurer?",
    'request_insurer': 'Request your insurer',
    'insurer_requested': "Thanks — we'll get in touch with them.",
    'remove_coverage': 'Remove coverage',

    // Covered dispatch
    'use_my_insurance': 'Use my insurance',
    'pay_myself': 'Pay myself',
    'covered_by': 'Covered by',
    'you_pay_nothing': 'You pay nothing',
    'covered_badge': 'Covered',
    'insurance_job': 'Insurance job',
    'policy_label': 'Policy',

    // No approved truck
    'no_approved_provider_title': 'No approved truck nearby',
    'no_approved_provider_message':
        "We couldn't reach a tow truck approved by your insurer near you. "
            'You can pay for the service yourself, or we can reach the nearest '
            'approved truck anyway.',
    'request_paid_instead': 'Pay for it myself',
    'nearest_approved_anyway': 'Reach the nearest approved truck',
    'longer_wait_warning':
        "It's outside their usual zone, so expect a longer wait.",
    'escalated_badge': 'Extended search',
    'outside_your_zone': 'Outside your service zone',

    // Provider insurance setup
    'approved_insurers': 'Approved Insurers',
    'approved_insurers_hint':
        'Pick only the insurers that have approved you as a vendor. Leave it '
            'empty to take cash jobs only.',
    'select_insurers': 'Select insurers',
    'amount_to_invoice': 'Amount to invoice',
    'no_insurance_work': 'Cash jobs only — no insurance work',

    // Coverage errors
    'coverage_not_applicable':
        'This policy does not cover the service you chose.',
    'payer_not_approved': "You are not approved by this customer's insurer.",
  };

  // ==================== ARABIC STRINGS ====================
  static const Map<String, String> _arabicStrings = {
    // Services & mutual accept
    'select_service': 'اختر الخدمة',
    'service_you_need': 'ما الخدمة التي تحتاجها؟',
    'offered_services': 'الخدمات المقدمة',
    'request_help_now': 'اطلب المساعدة الآن',
    'where_need_help': 'أين تحتاج المساعدة؟',
    'est_arrival': 'الوصول المتوقع',
    'save_configuration': 'حفظ الإعدادات',
    'available_for_dispatch': 'متاح لاستقبال الطلبات',
    'provider_setup': 'إعداد مزود الخدمة',
    'provider_setup_desc': 'اضبط خدماتك وابدأ في استقبال طلبات المساعدة.',
    'provider_wants_to_help': 'مزود خدمة قريب يريد مساعدتك.',
    'accept_start': 'قبول والبدء',
    'decline_find_another': 'رفض — ابحث عن آخر',
    'waiting_for_customer_confirm': 'بانتظار تأكيد العميل…',
    'finish_job_first': 'أكمل المهمة الحالية أو ألغِها أولاً.',
    'activity': 'النشاط',
    'no_activity_yet': 'لا يوجد نشاط بعد',
    'active_job': 'مهمة نشطة',
    'enter_phone_title': 'أدخل رقم الهاتف',
    'otp_subtitle': 'سنرسل رمزًا لمرة واحدة للتحقق من حسابك.',
    'send_otp': 'إرسال الرمز',
    'terms_agree': 'بالمتابعة، فإنك توافق على شروط الخدمة وسياسة الخصوصية.',
    'emergency': 'طوارئ',

    // App General
    'change_language': 'تغيير اللغة',
    'more_options': 'المزيد من الخيارات',
    'app_name': 'ساعد',
    'app_tagline': 'خدمة السحب الطارئة',
    'emergency_service': 'خدمة طوارئ 24/7',
    'location': 'مسقط، عُمان',

    // Home Screen
    'i_need_help': 'أحتاج مساعدة',
    'request_towing_service': 'اطلب خدمة سحب لمركبتي',
    'im_a_provider': 'أنا مزود خدمة',
    'manage_my_service': 'إدارة توفر خدمة السحب الخاصة بي',
    'register_new_service': 'تسجيل خدمة جديدة',
    'access_my_service': 'الدخول لخدمتي',
    'login_with_phone': 'تسجيل الدخول برقم الهاتف',
    'provider_options': 'خيارات مزود الخدمة',
    'choose_how_to_continue': 'اختر كيف تريد المتابعة',

    // Provider Login
    'provider_login': 'تسجيل دخول مزود الخدمة',
    'enter_phone_number': 'أدخل رقم هاتفك المسجل',
    'phone_number': 'رقم الهاتف',
    'login': 'تسجيل الدخول',
    'or': 'أو',
    'no_account_found': 'لم يتم العثور على حساب بهذا الرقم.\nيرجى التسجيل أولاً.',
    'login_failed': 'فشل تسجيل الدخول. يرجى التحقق من الاتصال والمحاولة مرة أخرى.',
    'use_registered_phone': 'استخدم نفس رقم الهاتف الذي سجلت به للوصول إلى حسابك.',

    // Provider Registration
    'register_your_service': 'سجل خدمتك',
    'join_saaed': 'انضم إلى ساعد',
    'register_and_receive_jobs': 'سجل خدمة السحب الخاصة بك وابدأ في استقبال طلبات العمل',
    'personal_info': 'المعلومات الشخصية',
    'full_name': 'الاسم الكامل',
    'enter_full_name': 'أدخل اسمك الكامل',
    'vehicle_info': 'معلومات المركبة',
    'vehicle_type': 'نوع المركبة',
    'vehicle_plate': 'لوحة المركبة',
    'service_radius': 'نطاق الخدمة (كم)',
    'your_current_location': 'موقعك الحالي',
    'getting_location': 'جاري تحديد الموقع...',
    'register_my_service': 'تسجيل خدمتي',
    'agree_to_terms': 'بالتسجيل، أنت توافق على شروط الخدمة',
    'registration_failed': 'فشل التسجيل',

    // Service Types
    'service_towing': 'سحب',
    'service_flat_tire': 'إطار مثقوب',
    'service_fuel': 'وقود',
    'service_jump_start': 'شحن البطارية',

    // Vehicle Types
    'flatbed': 'سطحة',
    'tow_truck': 'ونش',
    'crane': 'رافعة',
    'recovery': 'إنقاذ',

    // Provider Dashboard
    'provider_dashboard': 'لوحة تحكم مزود الخدمة',
    'online': 'متصل',
    'offline': 'غير متصل',
    'go_online': 'الاتصال',
    'go_offline': 'قطع الاتصال',
    'incoming_requests': 'الطلبات الواردة',
    'no_requests_yet': 'لا توجد طلبات بعد',
    'waiting_for_customers': 'في انتظار طلبات العملاء.\nتأكد من أنك متصل (المؤشر الأخضر أعلاه).',
    'make_online_to_receive': 'اتصل لاستقبال الطلبات',
    'youre_offline': 'أنت غير متصل',
    'toggle_to_receive_requests': 'قم بتبديل حالتك للبدء في استقبال الطلبات',
    'rating': 'التقييم',
    'jobs': 'الأعمال',
    'km_radius': 'كم نطاق',
    'accept_job': 'قبول العمل',
    'request_accepted': 'تم قبول الطلب! جاري التوجه...',

    // Active Job
    'pickup_location': 'موقع الاستلام',
    'customer_location': 'موقع العميل',
    'ive_arrived': 'لقد وصلت',
    'tap_when_arrived': 'اضغط عند الوصول للعميل',
    'on_duty': 'في الخدمة',
    'start_towing': 'بدء السحب',
    'tap_when_start': 'اضغط عند بدء سحب المركبة',
    'start_service': 'بدء الخدمة',
    'finish': 'إنهاء',
    'finish_job': 'إنهاء العمل',
    'finish_service': 'إنهاء الخدمة',
    'provider_arrived_meet': 'وصل مزود الخدمة. يرجى مقابلته عند مركبتك.',
    'arrived_at_customer': 'لقد وصلت. ساعد العميل ثم اضغط إنهاء الخدمة.',
    'service_in_progress': 'الخدمة قيد التنفيذ',
    'choose_service_type': 'ما نوع الخدمة؟',
    'on_site_assistance': 'مساعدة في الموقع',
    'tow_to_destination': 'سحب إلى وجهة',
    'set_destination': 'تحديد الوجهة',
    'open_navigation': 'فتح الملاحة',
    'service_duration': 'مدة الخدمة',
    'rate_service': 'قيّم الخدمة',
    'how_was_service': 'كيف كانت تجربتك؟',
    'submit_rating': 'إرسال',
    'skip': 'تخطي',
    'thanks_for_rating': 'شكراً لتقييمك!',
    'new_provider': 'جديد',
    'complete_job': 'إكمال العمل',
    'tap_when_complete': 'اضغط عند اكتمال العمل واستلام الدفع',
    'job_completed': 'تم إكمال العمل!',
    'back_to_dashboard': 'العودة للوحة التحكم',
    'navigate': 'الملاحة',
    'complete_job_question': 'إكمال العمل؟',
    'confirm_complete': 'يرجى التأكيد أنك:\n• أكملت خدمة السحب\n• استلمت الدفع من العميل',
    'not_yet': 'ليس بعد',
    'yes_complete': 'نعم، إكمال',

    // Cancellation
    'request_cancelled': 'تم إلغاء الطلب',
    'customer_cancelled': 'قام العميل بإلغاء هذا الطلب.',
    'update_location_question': 'تحديث موقعك؟',
    'update_location_desc': 'قد تكون في موقع مختلف الآن.\n\nهل تريد تحديث موقعك الحالي للأعمال الجديدة؟',
    'keep_old_location': 'إبقاء الموقع القديم',
    'update_location': 'تحديث الموقع',
    'location_updated': 'تم تحديث الموقع بنجاح!',

    // Requester - Location
    'where_is_your_car': 'أين سيارتك؟',
    'select_pickup_location': 'حدد الموقع الذي تحتاج فيه مركبتك للسحب',
    'use_my_current_location': 'استخدام موقعي الحالي',
    'pick_location_on_map': 'اختيار الموقع على الخريطة',
    'tap_on_map_to_select': 'اضغط على الخريطة للاختيار',
    'latitude': 'خط العرض',
    'longitude': 'خط الطول',
    'confirm_location': 'تأكيد الموقع',

    // Requester - Details
    'request_details': 'تفاصيل الطلب',
    'what_type_of_vehicle': 'ما نوع مركبتك؟',
    'vehicle_description': 'وصف المركبة (اختياري)',
    'whats_the_problem': 'ما المشكلة؟',
    'additional_details': 'تفاصيل إضافية',
    'request_towing_now': 'اطلب السحب الآن',
    'skip_details': 'تخطي التفاصيل والطلب الآن',
    'change_location': 'تغيير الموقع',

    // Vehicle Types (Requester)
    'sedan': 'سيدان',
    'suv': 'دفع رباعي',
    'van': 'فان',
    'sports_car': 'سيارة رياضية',
    'pickup_truck': 'بيك أب',
    'motorcycle': 'دراجة نارية',

    // Problems
    'flat_tire': 'إطار مثقوب',
    'engine_wont_start': 'المحرك لا يعمل',
    'accident': 'حادث/تصادم',
    'out_of_fuel': 'نفاد الوقود',
    'battery_dead': 'البطارية فارغة',
    'locked_out': 'مغلق بالخارج',
    'overheated': 'ارتفاع حرارة المحرك',
    'other': 'أخرى',

    // Tracking
    'your_location': 'موقعك',
    'request_towing': 'طلب السحب',
    'cash_payment': 'الدفع نقداً للسائق',
    'searching': 'جاري البحث...',
    'waiting_for_response': 'في انتظار الرد',
    'help_is_on_the_way': 'المساعدة في الطريق!',
    'provider_arrived': 'وصل مزود الخدمة',
    'towing_in_progress': 'السحب قيد التنفيذ',
    'completed': 'مكتمل',
    'cancelled': 'ملغى',
    'waiting_for_provider': 'في انتظار قبول مزود خدمة',
    'request_sent_to_providers': 'تم إرسال طلبك إلى مشغلي السحب القريبين.\nسيتم إعلامك عندما يقبل أحدهم.',
    'tap_refresh_to_check': 'اضغط تحديث للتحقق من التحديثات',
    'cancel_request': 'إلغاء الطلب',
    'confirm_pickup': 'تأكيد الاستلام',
    'service_completed': 'اكتملت الخدمة!',
    'thank_you': 'شكراً لاستخدامك ساعد',
    'done': 'تم',
    'go_back': 'العودة',
    'cancel_request_question': 'إلغاء الطلب؟',
    'cancel_request_warning': 'هل أنت متأكد من إلغاء هذا الطلب؟ إذا كان مزود الخدمة في الطريق، يرجى التواصل معه مباشرة.',
    'no_keep': 'لا، إبقاء',
    'yes_cancel': 'نعم، إلغاء',
    'finding_provider': 'جاري البحث عن أقرب مزود خدمة متاح...',
    'please_wait': 'يرجى الانتظار، قد يستغرق هذا لحظة',
    'calling': 'جاري الاتصال',
    'copy': 'نسخ',

    // Route Info
    'distance': 'المسافة',
    'eta': 'الوقت المتوقع',
    'min': 'دقيقة',
    'km': 'كم',

    // OTP / Auth
    'verify_phone': 'تحقق من رقم هاتفك',
    'enter_otp': 'أدخل الرمز المكون من 4 أرقام',
    'otp_sent_to': 'أرسلنا رمزاً إلى',
    'resend_code': 'إعادة إرسال الرمز',
    'verify': 'تحقق',
    'send_code': 'إرسال الرمز',
    'invalid_code': 'رمز غير صحيح أو منتهي',
    'sending_code': 'جاري إرسال الرمز...',
    'dev_code_hint': 'رمز التطوير: 1234',
    'logout': 'تسجيل الخروج',

    // Provider Settings
    'settings': 'الإعدادات',
    'edit_profile': 'تعديل الملف الشخصي',
    'save_changes': 'حفظ التغييرات',
    'profile_updated': 'تم تحديث الملف الشخصي',
    'profile_update_failed': 'تعذر حفظ التغييرات. حاول مرة أخرى.',
    'contact_provider': 'تواصل مع مزود الخدمة',

    // Errors
    'error': 'خطأ',
    'retry': 'إعادة المحاولة',
    'no_connection': 'لا يوجد اتصال',
    'unable_to_get_location': 'تعذر الحصول على موقعك. يرجى المحاولة مرة أخرى.',
    'please_enter_name': 'يرجى إدخال اسمك',
    'please_enter_phone': 'يرجى إدخال رقم هاتفك',
    'please_enter_valid_phone': 'يرجى إدخال رقم هاتف صحيح',
    'please_enter_plate': 'يرجى إدخال لوحة مركبتك',
    'please_enter_radius': 'يرجى إدخال نطاق الخدمة',
    'please_enter_valid_radius': 'يرجى إدخال نطاق صحيح',

    // Enhancements V2
    'active_request_banner': 'لديك طلب نشط',
    'resume': 'متابعة',
    'where_is_your_car_subtitle': 'حدد نقطة الاستلام حتى تصلك المساعدة',
    'vehicle_being_towed': 'جاري سحب مركبتك',
    'great_work_next_job': 'عمل رائع! جاهز للمهمة التالية.',
    'estimated_fare': 'الأجرة المتوقعة',
    'final_fare': 'الأجرة النهائية',
    'fare': 'الأجرة',
    'schedule_for_later': 'جدولة لوقت لاحق',
    'scheduled_for': 'مجدول في',
    'asap': 'في أقرب وقت',
    'select_datetime': 'اختر التاريخ والوقت',
    'request_scheduled': 'تمت جدولة طلبك',
    'status_scheduled': 'مجدول',
    'status_in_progress': 'الخدمة قيد التنفيذ',
    'pick_dropoff': 'اختر موقع التسليم',
    'dropoff_location': 'موقع التسليم',
    'dropoff_optional': 'التسليم (اختياري)',
    'pickup': 'الاستلام',
    'dropoff': 'التسليم',
    'add_photo': 'إضافة صورة',
    'change_photo': 'تغيير الصورة',
    'photo_of_vehicle': 'صورة مركبتك',
    'chat': 'محادثة',
    'chat_with_provider': 'محادثة مع مزود الخدمة',
    'chat_with_customer': 'محادثة مع العميل',
    'type_message': 'اكتب رسالة…',
    'send': 'إرسال',
    'no_messages_yet': 'لا توجد رسائل بعد',
    'earnings': 'الأرباح',
    'earnings_today': 'أرباح اليوم',
    'earnings_week': 'أرباح الأسبوع',
    'earnings_total': 'إجمالي الأرباح',
    'jobs_today': 'مهام اليوم',
    'jobs_week': 'مهام الأسبوع',
    'jobs_total': 'إجمالي المهام',
    'verified': 'موثّق',
    'verification_pending': 'بانتظار التوثيق',
    'awaiting_approval_title': 'بانتظار موافقة الإدارة',
    'awaiting_approval_message':
        'يجب أن يعتمد المسؤول حسابك قبل أن تتمكن من العمل واستقبال الطلبات.',
    'check_approval_status': 'التحقق من حالة الموافقة',
    'registration_pending_approval':
        'تم استلام تسجيلك — سيقوم المسؤول بمراجعة حسابك واعتماده قريبًا.',
    'rate_customer': 'قيّم العميل',
    'rate_customer_prompt': 'كيف كان تعاملك مع هذا العميل؟',
    'search_timeout_title': 'ما زلنا نبحث',
    'search_timeout_message':
        'لم يقبل أي مزود خدمة بعد. يمكنك مواصلة الانتظار أو إلغاء الطلب.',
    'keep_waiting': 'مواصلة الانتظار',
    'location_permission_title': 'الموقع مطلوب',
    'location_permission_message':
        'يحتاج تطبيق ساعد إلى موقعك للعثور على مزودي الخدمة القريبين. يرجى السماح بالوصول إلى الموقع من الإعدادات.',
    'open_settings': 'فتح الإعدادات',
    'history_error': 'تعذر تحميل السجل',
    'theme': 'المظهر',
    'theme_system': 'حسب النظام',
    'theme_light': 'فاتح',
    'theme_dark': 'داكن',
    'register': 'تسجيل',
    'welcome_registered': 'مرحباً بك! تم تسجيل خدمتك بنجاح.',
    'terms_registration':
        'بالتسجيل، فإنك توافق على شروط الخدمة وسياسة الخصوصية.',
    'navigate_to': 'التوجه إلى',
    'eta_label': 'الوصول المتوقع',
    'call': 'اتصال',
    'arriving_in_minutes': 'يصل خلال',
    'minutes_short': 'د',
    'meters_short': 'م',
    'away_from_vehicle': 'تبعد حوالي {distance} عن مركبتك',
    'minimize_map': 'تصغير الخريطة',
    'maximize_map': 'تكبير الخريطة',
    'no_providers_nearby': 'لا يوجد مزودو خدمة قريبون حالياً',
    'load_more': 'تحميل المزيد',
    'service': 'خدمة',
    'omr': 'ر.ع',
    'vehicle_hint': 'مثال: تويوتا كامري بيضاء 2020',
    'problem_hint': 'صف المشكلة (اختياري)',
    'refresh_status': 'تحديث الحالة',
    'gallery': 'المعرض',
    'camera': 'الكاميرا',
    'provider_found_confirm': 'تم العثور على مزود خدمة — تأكيد؟',

    // Pricing
    'set_estimated_price': 'تحديد السعر التقديري',
    'update_estimated_price': 'تعديل السعر التقديري',
    'price_omr': 'السعر (ر.ع)',
    'invalid_amount': 'أدخل مبلغاً صحيحاً',
    'proposed_price': 'السعر المقترح',
    'price_not_set': 'لم يُتفق على السعر بعد',
    'price_to_be_agreed':
        'يتم الاتفاق على السعر مع مزود الخدمة في المحادثة بعد قبوله.',
    'save': 'حفظ',

    // Trip states
    'trip_finding_driver': 'جاري البحث عن سائق',
    'trip_driver_on_way': 'السائق في الطريق إليك',
    'trip_driver_arrived': 'وصل السائق',
    'trip_in_service': 'الخدمة جارية',
    'trip_completed': 'اكتملت الخدمة',

    // Trip notification
    'notif_channel_name': 'تحديثات الرحلة',
    'notif_channel_desc': 'تحديثات مباشرة عن طلب المساعدة على الطريق.',
    'notif_tap_to_view': 'اضغط للعرض',
    'notif_finding_driver': 'جاري البحث عن سائق لك…',
    'notif_driver_assigned': 'سائق بانتظار تأكيدك',
    'notif_driver_on_way': 'السائق في الطريق إليك',
    'notif_driver_on_way_named': '{name} في الطريق إليك',
    'notif_driver_arrived': 'وصل السائق',
    'notif_driver_arrived_named': 'وصل {name}',
    'notif_eta_minutes': 'يبعد {minutes} دقيقة',
    'notif_in_service': 'الخدمة جارية',
    'notif_job_active': 'لديك مهمة نشطة',
    'notif_job_awaiting_customer': 'بانتظار تأكيد العميل',

    // One-tap dispatch
    'help_driver_find_you': 'ساعد السائق في الوصول إليك',
    'help_driver_find_you_subtitle': 'أضف مركبتك والمشكلة أثناء الانتظار.',
    'add_details': 'إضافة التفاصيل',
    'details_saved': 'تم حفظ التفاصيل',
    'save_details': 'حفظ التفاصيل',
    'adjust_pin': 'تعديل الموقع',
    'book_for_later': 'احجز لوقت لاحق',
    'requesting_help': 'جاري طلب المساعدة…',
    'request_failed_retry': 'تعذّر إرسال طلبك. حاول مرة أخرى.',
    'share_trip': 'مشاركة الرحلة',
    'share_trip_message': 'أنا أتلقى مساعدة على الطريق عبر سائد. الحالة: {status}',
    'driver_label': 'السائق',
    'plate_label': 'رقم اللوحة',
    'accept_with_price': 'قبول مقابل {price}',
    'set_price_to_accept': 'حدّد سعرك للقبول',
    'price_required_to_accept': 'أدخل سعراً بين 0.500 و 500 ر.ع',
    'arrived_automatically': 'تم تسجيل الوصول تلقائياً',
    'become_a_provider': 'كن مزود خدمة',
    'optional_label': 'اختياري',

    // My vehicles
    'my_vehicles': 'مركباتي',
    'add_vehicle': 'إضافة مركبة',
    'edit_vehicle': 'تعديل المركبة',
    'plate_number': 'رقم اللوحة',
    'vehicle_make': 'الشركة المصنعة',
    'vehicle_model': 'الطراز',
    'vehicle_color': 'اللون',
    'set_as_default': 'اجعلها الافتراضية',
    'default_vehicle': 'الافتراضية',
    'no_vehicles_yet': 'لم تُضف أي مركبة بعد',
    'delete_vehicle': 'حذف المركبة',
    'confirm_delete': 'هل أنت متأكد من الحذف؟',

    // My insurance
    'my_insurance': 'تأميني',
    'add_insurance': 'إضافة تأمين',
    'insurance_provider': 'شركة التأمين',
    'policy_number': 'رقم الوثيقة',
    'valid_until': 'سارية حتى',
    'covered_services': 'الخدمات المغطاة',
    'no_coverage_yet': 'لم تُضف أي تغطية تأمينية بعد',
    'insurer_not_listed': 'لا تجد شركة تأمينك؟',
    'request_insurer': 'اطلب إضافة شركتك',
    'insurer_requested': 'شكراً لك — سنتواصل معهم.',
    'remove_coverage': 'إزالة التغطية',

    // Covered dispatch
    'use_my_insurance': 'استخدم تأميني',
    'pay_myself': 'سأدفع بنفسي',
    'covered_by': 'التغطية من',
    'you_pay_nothing': 'لن تدفع شيئاً',
    'covered_badge': 'مغطى بالتأمين',
    'insurance_job': 'مهمة تأمين',
    'policy_label': 'الوثيقة',

    // No approved truck
    'no_approved_provider_title': 'لا توجد مركبة معتمدة قريبة',
    'no_approved_provider_message':
        'لم نتمكن من الوصول إلى مركبة سحب معتمدة من شركة تأمينك بالقرب منك. '
            'يمكنك دفع تكلفة الخدمة بنفسك، أو نتواصل مع أقرب مركبة معتمدة رغم '
            'بُعدها.',
    'request_paid_instead': 'سأدفع التكلفة بنفسي',
    'nearest_approved_anyway': 'تواصل مع أقرب مركبة معتمدة',
    'longer_wait_warning': 'المركبة خارج نطاق خدمتها المعتاد، لذا توقّع انتظاراً أطول.',
    'escalated_badge': 'بحث موسّع',
    'outside_your_zone': 'خارج نطاق خدمتك',

    // Provider insurance setup
    'approved_insurers': 'شركات التأمين المعتمدة',
    'approved_insurers_hint':
        'اختر فقط شركات التأمين التي اعتمدتك كمزود لديها. اتركها فارغة إذا كنت '
            'تقبل المهام النقدية فقط.',
    'select_insurers': 'اختر شركات التأمين',
    'amount_to_invoice': 'المبلغ المطلوب فوترته',
    'no_insurance_work': 'مهام نقدية فقط — بدون تأمين',

    // Coverage errors
    'coverage_not_applicable': 'هذه الوثيقة لا تغطي الخدمة التي اخترتها.',
    'payer_not_approved': 'أنت غير معتمد لدى شركة تأمين هذا العميل.',
  };
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['en', 'ar'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
