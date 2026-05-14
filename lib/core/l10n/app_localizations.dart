import 'package:flutter/material.dart';

/// App localization support for English and Arabic
class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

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
  String get finish => _translate('finish');
  String get finishJob => _translate('finish_job');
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

  // ==================== ENGLISH STRINGS ====================
  static const Map<String, String> _englishStrings = {
    // App General
    'app_name': 'SAAED',
    'app_tagline': 'Emergency Towing Service',
    'emergency_service': '24/7 Emergency Service',
    'location': 'Dubai, UAE',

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
    'finish': 'Finish',
    'finish_job': 'Finish Job',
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
  };

  // ==================== ARABIC STRINGS ====================
  static const Map<String, String> _arabicStrings = {
    // App General
    'app_name': 'ساعد',
    'app_tagline': 'خدمة السحب الطارئة',
    'emergency_service': 'خدمة طوارئ 24/7',
    'location': 'دبي، الإمارات',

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
    'finish': 'إنهاء',
    'finish_job': 'إنهاء العمل',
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
