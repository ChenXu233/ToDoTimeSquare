import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'i18n_en.dart';
import 'i18n_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of APPi18n
/// returned by `APPi18n.of(context)`.
///
/// Applications need to include `APPi18n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'i18n/i18n.dart';
///
/// return MaterialApp(
///   localizationsDelegates: APPi18n.localizationsDelegates,
///   supportedLocales: APPi18n.supportedLocales,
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
/// be consistent with the languages listed in the APPi18n.supportedLocales
/// property.
abstract class APPi18n {
  APPi18n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static APPi18n? of(BuildContext context) {
    return Localizations.of<APPi18n>(context, APPi18n);
  }

  static const LocalizationsDelegate<APPi18n> delegate = _APPi18nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// The title of the application
  ///
  /// In en, this message translates to:
  /// **'Todo Time Square'**
  String get appTitle;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @startupSlowHint.
  ///
  /// In en, this message translates to:
  /// **'First launch can take a moment. Please wait…'**
  String get startupSlowHint;

  /// The welcome message displayed on the application launch
  ///
  /// In en, this message translates to:
  /// **'Welcome to Todo Time Square'**
  String get welcomeMessage;

  /// The label for the add task button
  ///
  /// In en, this message translates to:
  /// **'Add Task'**
  String get addTask;

  /// Button text to add a new todo
  ///
  /// In en, this message translates to:
  /// **'Add Todo'**
  String get addTodo;

  /// The label for the task name input field
  ///
  /// In en, this message translates to:
  /// **'Task Name'**
  String get taskName;

  /// The label for the task description input field
  ///
  /// In en, this message translates to:
  /// **'Task Description'**
  String get taskDescription;

  /// The label for the task due date input field
  ///
  /// In en, this message translates to:
  /// **'Due Date'**
  String get taskDueDate;

  /// The label for the save button
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// The label for the cancel button
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// The label for the delete button
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// The label for the edit button
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// The label for the completed tasks filter
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// The label for the all tasks filter
  ///
  /// In en, this message translates to:
  /// **'All Tasks'**
  String get allTasks;

  /// The label for the today tasks filter
  ///
  /// In en, this message translates to:
  /// **'Today\'s Tasks'**
  String get todayTasks;

  /// The label for the upcoming tasks filter
  ///
  /// In en, this message translates to:
  /// **'Upcoming Tasks'**
  String get upcomingTasks;

  /// The label for the settings menu item
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// The label for the dark mode toggle
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get darkMode;

  /// The label for the theme mode selection
  ///
  /// In en, this message translates to:
  /// **'Theme Mode'**
  String get themeMode;

  /// The label for light theme
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// The label for dark theme
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// The label for system theme
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// The label for the language selection
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// The label for the notification settings
  ///
  /// In en, this message translates to:
  /// **'Notification'**
  String get notification;

  /// The label for the about section
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// The title for the pomodoro timer feature
  ///
  /// In en, this message translates to:
  /// **'Pomodoro Timer'**
  String get pomodoroTitle;

  /// The label for the start button
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// The label for the start task action
  ///
  /// In en, this message translates to:
  /// **'Start Task'**
  String get startTask;

  /// The label for the pause button
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// The label for the resume button
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// The label for the reset button
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// The label for the focus time duration
  ///
  /// In en, this message translates to:
  /// **'Focus Time'**
  String get focusTime;

  /// The label for the short break duration
  ///
  /// In en, this message translates to:
  /// **'Short Break'**
  String get shortBreak;

  /// The label for the long break duration
  ///
  /// In en, this message translates to:
  /// **'Long Break'**
  String get longBreak;

  /// The status text for focus mode
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get pomodoroStatusFocus;

  /// The status text for short break mode
  ///
  /// In en, this message translates to:
  /// **'Short Break'**
  String get pomodoroStatusShortBreak;

  /// The status text for long break mode
  ///
  /// In en, this message translates to:
  /// **'Long Break'**
  String get pomodoroStatusLongBreak;

  /// Heading for the active task panel
  ///
  /// In en, this message translates to:
  /// **'Current Task'**
  String get currentTask;

  /// Button label to mark task completed
  ///
  /// In en, this message translates to:
  /// **'Complete Task'**
  String get completeTask;

  /// Dialog title shown after finishing a task
  ///
  /// In en, this message translates to:
  /// **'Task Completed'**
  String get taskCompletedDialogTitle;

  /// Dialog message shown after finishing a task
  ///
  /// In en, this message translates to:
  /// **'Awesome focus! Your task is now complete. Celebrate the win or pick another mission when you\'re ready.'**
  String get taskCompletedDialogMessage;

  /// Button label inside completion dialog
  ///
  /// In en, this message translates to:
  /// **'Keep Going'**
  String get taskCompletedDialogButton;

  /// The label for the help section
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get help;

  /// The label for the importance level
  ///
  /// In en, this message translates to:
  /// **'Importance'**
  String get importance;

  /// The label for the duration field
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get duration;

  /// The label for the start time field
  ///
  /// In en, this message translates to:
  /// **'Start Time'**
  String get startTime;

  /// The text displayed when a value is not set
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get notSet;

  /// The text for low importance level
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get low;

  /// The text for medium importance level
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get medium;

  /// The text for high importance level
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get high;

  /// Daily frequency label
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get daily;

  /// Weekly frequency label
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get weekly;

  /// Text shown when task has no metadata
  ///
  /// In en, this message translates to:
  /// **'No metadata'**
  String get noMeta;

  /// The validation message for empty title
  ///
  /// In en, this message translates to:
  /// **'Please enter a title'**
  String get pleaseEnterTitle;

  /// The title for pomodoro settings
  ///
  /// In en, this message translates to:
  /// **'Pomodoro Settings'**
  String get pomodoroSettings;

  /// The title for pomodoro technique information
  ///
  /// In en, this message translates to:
  /// **'Pomodoro Technique'**
  String get pomodoroInfo;

  /// The description content explaining the pomodoro technique
  ///
  /// In en, this message translates to:
  /// **'The Pomodoro Technique uses a timer to break work into intervals, traditionally 25 minutes in length, separated by short breaks. This app simplifies it to just Focus and Short Break cycles.'**
  String get pomodoroInfoContent;

  /// The meesgae of the home
  ///
  /// In en, this message translates to:
  /// **'Focus. Organize. Achieve.'**
  String get homeMessage;

  /// The label for the alarm sound setting
  ///
  /// In en, this message translates to:
  /// **'Alarm Sound'**
  String get alarmSound;

  /// The version of the app
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// A message from the developer about the app
  ///
  /// In en, this message translates to:
  /// **'This app is a project I had in mind when I was working on it. I hope it can help others better manage their time and tasks. If you have any suggestions or feedback, please feel free to contact me!'**
  String get somethingIWantToSay;

  /// The label for details button
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get details;

  /// The label for share button
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// Detailed description of the app and its unique features
  ///
  /// In en, this message translates to:
  /// **'ToDoTimeSquare is a productivity app designed specifically for those who prefer a flexible and open cognitive style (P type personality in MBTI). Its core innovation lies in deeply integrating an unstructured dynamic task pool with the standard Pomodoro Technique, forming a \'free choice, focused execution\' cycle system: The app provides an open to-do list as a \'task reserve pool\' without mandatory ordering, allowing users to add or delete tasks at any time. Users do not need to plan their entire day\'s schedule in advance; instead, they can instantly select a single task from the pool based on their current state and interests, then start a customized Pomodoro timer (e.g., 25 minutes of focus + 5 minutes of break) to enter a protected flow sprint phase. After each Pomodoro session, the system provides immediate visual feedback and data statistics, automatically marking the task as completed. Users can either continue with the same task for the next sprint or freely choose a new goal from the list without any burden. This design effectively reduces decision-making barriers and procrastination tendencies by breaking down macro planning pressure into micro autonomous action units, transforming a flexible and scattered thinking style into sustainable focused productivity. Time management is no longer a framework that restricts exploration but a tool that supports spontaneous creation.'**
  String get appdetails;

  /// The label for the statistics section
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statistics;

  /// Label for reminder mode setting
  ///
  /// In en, this message translates to:
  /// **'Reminder Mode'**
  String get reminderMode;

  /// Label for auto-play background music setting
  ///
  /// In en, this message translates to:
  /// **'Auto-play background music'**
  String get autoPlayBackgroundMusic;

  /// Subtitle/description for auto-play background music setting
  ///
  /// In en, this message translates to:
  /// **'Resume/pause background music when timer starts or pauses'**
  String get autoPlayBackgroundMusicSubtitle;

  /// Label for no reminder
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get reminderNone;

  /// Label for notification only reminder
  ///
  /// In en, this message translates to:
  /// **'Notification Only'**
  String get reminderNotification;

  /// Label for alarm only reminder
  ///
  /// In en, this message translates to:
  /// **'Alarm Only'**
  String get reminderAlarm;

  /// Label for all reminders
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get reminderAll;

  /// The label for the parent task dropdown
  ///
  /// In en, this message translates to:
  /// **'Parent Task'**
  String get parentTask;

  /// The label for no parent task option
  ///
  /// In en, this message translates to:
  /// **'No Parent Task'**
  String get noparent;

  /// The label for the reset to default button
  ///
  /// In en, this message translates to:
  /// **'Reset to Default'**
  String get resetToDefault;

  /// The label for minutes
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get min;

  /// Music library title
  ///
  /// In en, this message translates to:
  /// **'Music Library'**
  String get musicLibrary;

  /// Title for music cache section
  ///
  /// In en, this message translates to:
  /// **'Music Cache'**
  String get musicCache;

  /// Label prefix for current cache size
  ///
  /// In en, this message translates to:
  /// **'Current cache:'**
  String get currentCache;

  /// Label for max cache input
  ///
  /// In en, this message translates to:
  /// **'Max cache (MB)'**
  String get maxCacheMb;

  /// Button label to clear cache
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearCache;

  /// Label for source code link
  ///
  /// In en, this message translates to:
  /// **'Source Code'**
  String get sourceCode;

  /// Snackbar text when cache max updated
  ///
  /// In en, this message translates to:
  /// **'Cache max updated'**
  String get cacheMaxUpdated;

  /// Snackbar text when cache cleared
  ///
  /// In en, this message translates to:
  /// **'Cache cleared'**
  String get cacheCleared;

  /// Snackbar text when URL cannot be opened
  ///
  /// In en, this message translates to:
  /// **'Could not open URL'**
  String get couldNotOpenUrl;

  /// No local music imported message
  ///
  /// In en, this message translates to:
  /// **'No local music imported'**
  String get noLocalMusicImported;

  /// Import from device button label
  ///
  /// In en, this message translates to:
  /// **'Import from Device'**
  String get importFromDevice;

  /// Add more button label
  ///
  /// In en, this message translates to:
  /// **'Add More'**
  String get addMore;

  /// Tab label: Local
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get localTab;

  /// Tab label: Default
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultTab;

  /// Tab label: Radio
  ///
  /// In en, this message translates to:
  /// **'Radio'**
  String get radioTab;

  /// No default tracks available message
  ///
  /// In en, this message translates to:
  /// **'No default tracks available'**
  String get noDefaultTracks;

  /// No radio stations available message
  ///
  /// In en, this message translates to:
  /// **'No radio stations available'**
  String get noRadioStationsAvailable;

  /// No music selected message
  ///
  /// In en, this message translates to:
  /// **'No music selected'**
  String get noMusicSelected;

  /// No local music available message
  ///
  /// In en, this message translates to:
  /// **'No local music available'**
  String get noLocalMusicAvailable;

  /// Playback mode: list loop
  ///
  /// In en, this message translates to:
  /// **'List Loop'**
  String get listLoop;

  /// Playback mode: shuffle
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get shuffle;

  /// Playback mode: radio
  ///
  /// In en, this message translates to:
  /// **'Radio Mode'**
  String get radioMode;

  /// Volume control dialog title
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volume;

  /// Close button label
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Message shown when no tasks exist
  ///
  /// In en, this message translates to:
  /// **'No tasks yet'**
  String get noTasksYet;

  /// Title for task actions menu
  ///
  /// In en, this message translates to:
  /// **'Task Actions'**
  String get taskActions;

  /// Label for today's focus time
  ///
  /// In en, this message translates to:
  /// **'Today\'s Focus'**
  String get todayFocus;

  /// Label for this week's focus time
  ///
  /// In en, this message translates to:
  /// **'This Week\'s Focus'**
  String get thisWeekFocus;

  /// Label for total accumulated focus time
  ///
  /// In en, this message translates to:
  /// **'Total Focus'**
  String get totalFocus;

  /// Suffix for number of sessions today
  ///
  /// In en, this message translates to:
  /// **'sessions today'**
  String get sessionsToday;

  /// Label for task completion rate
  ///
  /// In en, this message translates to:
  /// **'Task Completion Rate'**
  String get taskCompletionRate;

  /// Text showing number of completed tasks
  ///
  /// In en, this message translates to:
  /// **'{count} completed'**
  String tasksCompleted(int count);

  /// Text showing total number of tasks
  ///
  /// In en, this message translates to:
  /// **'{count} total'**
  String tasksTotal(int count);

  /// Title for weekly focus trend chart
  ///
  /// In en, this message translates to:
  /// **'Weekly Focus Trend'**
  String get weeklyFocusTrend;

  /// Title for task focus ranking list
  ///
  /// In en, this message translates to:
  /// **'Task Focus Ranking'**
  String get taskFocusRanking;

  /// Message shown when no focus data available
  ///
  /// In en, this message translates to:
  /// **'Start focusing to see trends'**
  String get noFocusDataYet;

  /// Text showing number of focus sessions
  ///
  /// In en, this message translates to:
  /// **'{count} sessions'**
  String focusSessions(int count);

  /// Abbreviation for minutes
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get minutes;

  /// Prefix for top ranking
  ///
  /// In en, this message translates to:
  /// **'Top {count}'**
  String topRanking(int count);

  /// Title for the focus trend chart
  ///
  /// In en, this message translates to:
  /// **'Focus Trend'**
  String get focusTrend;

  /// Range selector label for last 7 days
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get last7Days;

  /// Range selector label for last 30 days
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get last30Days;

  /// Total focus minutes inside the selected trend range
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get rangeTotal;

  /// Average focus minutes per day inside the selected range
  ///
  /// In en, this message translates to:
  /// **'Daily avg'**
  String get dailyAverage;

  /// Best single day focus minutes inside the selected range
  ///
  /// In en, this message translates to:
  /// **'Best day'**
  String get bestDay;

  /// Title for task importance distribution
  ///
  /// In en, this message translates to:
  /// **'Importance breakdown'**
  String get importanceBreakdown;

  /// Number of tasks created today
  ///
  /// In en, this message translates to:
  /// **'Created today'**
  String get todayCreated;

  /// Number of tasks completed today
  ///
  /// In en, this message translates to:
  /// **'Completed today'**
  String get todayCompleted;

  /// Label for total accumulated focus sessions
  ///
  /// In en, this message translates to:
  /// **'Total sessions'**
  String get totalSessions;

  /// Label for average efficiency score
  ///
  /// In en, this message translates to:
  /// **'Avg efficiency'**
  String get averageEfficiency;

  /// Button label to expand a list
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showMore;

  /// Button label to collapse a list
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// Call to action shown when there is no focus data
  ///
  /// In en, this message translates to:
  /// **'Start focusing'**
  String get startFocusNow;

  /// Tooltip for refresh action
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// Title for habit tracking section
  ///
  /// In en, this message translates to:
  /// **'Habit Tracking'**
  String get habitTracking;

  /// Status text for checked-in habits
  ///
  /// In en, this message translates to:
  /// **'checked in'**
  String get checkedIn;

  /// Action text for check-in button
  ///
  /// In en, this message translates to:
  /// **'Check In'**
  String get checkIn;

  /// Message when habit check-in is successful
  ///
  /// In en, this message translates to:
  /// **'Great job! Keep it up!'**
  String get checkInSuccess;

  /// Text for habit streak days
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get streakDays;

  /// Title for adding a new habit
  ///
  /// In en, this message translates to:
  /// **'Add Habit'**
  String get addHabit;

  /// Title for current tasks section
  ///
  /// In en, this message translates to:
  /// **'Current Tasks'**
  String get currentTasks;

  /// Habit label
  ///
  /// In en, this message translates to:
  /// **'Habit'**
  String get habit;

  /// Title for editing an existing habit
  ///
  /// In en, this message translates to:
  /// **'Edit Habit'**
  String get editHabit;

  /// Label for habit name input
  ///
  /// In en, this message translates to:
  /// **'Habit Name'**
  String get habitName;

  /// Placeholder for habit name input
  ///
  /// In en, this message translates to:
  /// **'e.g., Read for 30 minutes'**
  String get habitNamePlaceholder;

  /// Label for habit description input
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get habitDescription;

  /// Label for habit color selection
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get habitColor;

  /// Message when no habits exist yet
  ///
  /// In en, this message translates to:
  /// **'No habits yet'**
  String get noHabitsYet;

  /// Prompt to create the first habit
  ///
  /// In en, this message translates to:
  /// **'Tap the button below to create your first habit'**
  String get createFirstHabit;

  /// Snackbar message when notification service fails to initialize
  ///
  /// In en, this message translates to:
  /// **'Notification service unavailable'**
  String get notificationServiceUnavailable;

  /// Debug message for successful database initialization
  ///
  /// In en, this message translates to:
  /// **'Database initialized successfully'**
  String get databaseInitSuccess;

  /// Debug message for failed database initialization
  ///
  /// In en, this message translates to:
  /// **'Database initialization failed'**
  String get databaseInitFailed;

  /// Auto language selection option
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get languageAuto;

  /// English language option
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// Chinese language option
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get languageChinese;

  /// Network timeout error message
  ///
  /// In en, this message translates to:
  /// **'Network connection timeout, please check your network settings'**
  String get errorNetworkTimeout;

  /// Network connection error message
  ///
  /// In en, this message translates to:
  /// **'Unable to connect to server, please check your network connection'**
  String get errorNetworkConnection;

  /// Network request failed message
  ///
  /// In en, this message translates to:
  /// **'Network request failed'**
  String get errorNetworkRequest;

  /// Domain resolution error message
  ///
  /// In en, this message translates to:
  /// **'Unable to resolve domain name, please check your network connection'**
  String get errorNetworkDomain;

  /// Generic network error message
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get errorNetworkGeneric;

  /// File not found error message
  ///
  /// In en, this message translates to:
  /// **'File does not exist, it may have been moved or deleted'**
  String get errorFileNotFound;

  /// File permission error message
  ///
  /// In en, this message translates to:
  /// **'No file access permission, please check app permission settings'**
  String get errorFilePermission;

  /// File in use error message
  ///
  /// In en, this message translates to:
  /// **'File is being used by another program, please close other apps and retry'**
  String get errorFileInUse;

  /// Generic file error message
  ///
  /// In en, this message translates to:
  /// **'File access error'**
  String get errorFileGeneric;

  /// Unsupported audio format message
  ///
  /// In en, this message translates to:
  /// **'Audio format not supported, unable to play this file'**
  String get errorAudioFormat;

  /// Audio duration error message
  ///
  /// In en, this message translates to:
  /// **'Unable to get audio duration information'**
  String get errorAudioDuration;

  /// Generic audio error message
  ///
  /// In en, this message translates to:
  /// **'Audio playback error'**
  String get errorAudioGeneric;

  /// Generic playback error message
  ///
  /// In en, this message translates to:
  /// **'Playback error'**
  String get errorPlaybackGeneric;

  /// Generic cache error message
  ///
  /// In en, this message translates to:
  /// **'Cache error'**
  String get errorCacheGeneric;

  /// Unknown error message
  ///
  /// In en, this message translates to:
  /// **'An error occurred'**
  String get errorUnknown;

  /// Retry button label
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Notification title when focus ends
  ///
  /// In en, this message translates to:
  /// **'Focus ended'**
  String get notificationFocusEnded;

  /// Notification title when break ends
  ///
  /// In en, this message translates to:
  /// **'Break ended'**
  String get notificationBreakEnded;

  /// Notification body when focus ends
  ///
  /// In en, this message translates to:
  /// **'Time for a break!'**
  String get notificationTimeToBreak;

  /// Notification body when break ends
  ///
  /// In en, this message translates to:
  /// **'Time to focus!'**
  String get notificationTimeToFocus;

  /// Notification skip button
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get notificationSkip;

  /// Notification reset button
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get notificationReset;

  /// Message when database is already initialized
  ///
  /// In en, this message translates to:
  /// **'Database already initialized'**
  String get databaseAlreadyInitialized;

  /// Message when database initialization is complete
  ///
  /// In en, this message translates to:
  /// **'Database initialization complete'**
  String get databaseInitComplete;

  /// Error when database not initialized
  ///
  /// In en, this message translates to:
  /// **'Database not initialized, please call initialize() first'**
  String get databaseNotInitialized;

  /// Default task name when unknown
  ///
  /// In en, this message translates to:
  /// **'Unknown task'**
  String get unknownTask;

  /// Message when migration is complete
  ///
  /// In en, this message translates to:
  /// **'Migration complete: {todosMigrated} tasks, {focusRecordsMigrated} records'**
  String migrationComplete(int todosMigrated, int focusRecordsMigrated);

  /// Hint text for parent task search
  ///
  /// In en, this message translates to:
  /// **'Search parent task...'**
  String get searchParentTask;

  /// Placeholder text for task search
  ///
  /// In en, this message translates to:
  /// **'Search tasks...'**
  String get searchTasks;

  /// Title for completed tasks section
  ///
  /// In en, this message translates to:
  /// **'Completed tasks'**
  String get completedTasks;

  /// Message when search returns no results
  ///
  /// In en, this message translates to:
  /// **'No results found'**
  String get noResultsFound;

  /// Hint text for duration selection
  ///
  /// In en, this message translates to:
  /// **'Select duration (hour:min)'**
  String get selectDurationHint;

  /// Text shown when dragging a task to convert it to a subtask
  ///
  /// In en, this message translates to:
  /// **'Release to convert to subtask'**
  String get dropToSubtask;

  /// Title for logout confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logoutConfirmTitle;

  /// Message for logout confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to logout?'**
  String get logoutConfirmMessage;

  /// Label for logout button
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// Prompt to tap to login
  ///
  /// In en, this message translates to:
  /// **'Tap to login'**
  String get tapToLogin;

  /// Login screen title
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginTitle;

  /// Register screen title
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get registerTitle;

  /// Username input placeholder
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernamePlaceholder;

  /// Email input placeholder
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailPlaceholder;

  /// Password input placeholder
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordPlaceholder;

  /// Confirm password input placeholder
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get confirmPasswordPlaceholder;

  /// Login button label
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginButton;

  /// Register button label
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get registerButton;

  /// Text for users without an account
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Register'**
  String get noAccount;

  /// Text for users with an account
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Login'**
  String get hasAccount;

  /// Login success message
  ///
  /// In en, this message translates to:
  /// **'Login successful'**
  String get loginSuccess;

  /// Login failed message
  ///
  /// In en, this message translates to:
  /// **'Login failed'**
  String get loginFailed;

  /// Registration success message
  ///
  /// In en, this message translates to:
  /// **'Registration successful'**
  String get registerSuccess;

  /// Registration failed message
  ///
  /// In en, this message translates to:
  /// **'Registration failed'**
  String get registerFailed;

  /// Error message when passwords don't match
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordMismatch;

  /// Username too short error message
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 3 characters'**
  String get usernameTooShort;

  /// Password too short error message
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get passwordTooShort;

  /// Invalid email error message
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email address'**
  String get invalidEmail;

  /// Title for export data dialog
  ///
  /// In en, this message translates to:
  /// **'Export Data'**
  String get exportData;

  /// Export button label
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// Label for data type selection
  ///
  /// In en, this message translates to:
  /// **'Data Types'**
  String get exportDataTypes;

  /// Label for export format selection
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get exportFormat;

  /// Description for JSON format
  ///
  /// In en, this message translates to:
  /// **'Structured data, easy to restore'**
  String get exportFormatJson;

  /// Description for CSV format
  ///
  /// In en, this message translates to:
  /// **'Table data, compatible with Excel'**
  String get exportFormatCsv;

  /// Label for date range selection
  ///
  /// In en, this message translates to:
  /// **'Date Range'**
  String get exportDateRange;

  /// Label for start date
  ///
  /// In en, this message translates to:
  /// **'Start Date'**
  String get startDate;

  /// Label for end date
  ///
  /// In en, this message translates to:
  /// **'End Date'**
  String get endDate;

  /// Status message when preparing export
  ///
  /// In en, this message translates to:
  /// **'Preparing export...'**
  String get exportPreparing;

  /// Success message after export
  ///
  /// In en, this message translates to:
  /// **'Exported {count} records to {filePath}'**
  String exportSuccess(int count, String filePath);

  /// Error message when no data type selected
  ///
  /// In en, this message translates to:
  /// **'Please select at least one data type'**
  String get exportNoDataTypeSelected;

  /// Title for data management section
  ///
  /// In en, this message translates to:
  /// **'Data Management'**
  String get dataManagement;

  /// Description for data export feature
  ///
  /// In en, this message translates to:
  /// **'Export your data in JSON or CSV format'**
  String get exportDataDescription;

  /// Label for tags
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// Button text to add tags
  ///
  /// In en, this message translates to:
  /// **'Add Tags'**
  String get addTags;

  /// Placeholder text for tag search
  ///
  /// In en, this message translates to:
  /// **'Search tags...'**
  String get searchTags;

  /// Message when no tags are available
  ///
  /// In en, this message translates to:
  /// **'No tags available'**
  String get noTagsAvailable;

  /// Message when no tags exist yet
  ///
  /// In en, this message translates to:
  /// **'No tags yet'**
  String get noTagsYet;

  /// Title for tag management screen
  ///
  /// In en, this message translates to:
  /// **'Tag Management'**
  String get tagManagement;

  /// Button text to create a tag
  ///
  /// In en, this message translates to:
  /// **'Create Tag'**
  String get createTag;

  /// Title for edit tag dialog
  ///
  /// In en, this message translates to:
  /// **'Edit Tag'**
  String get editTag;

  /// Title for delete tag dialog
  ///
  /// In en, this message translates to:
  /// **'Delete Tag'**
  String get deleteTag;

  /// Confirmation message when deleting a tag
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete tag \"{tagName}\"?'**
  String deleteTagConfirm(String tagName);

  /// Label for tag name input
  ///
  /// In en, this message translates to:
  /// **'Tag Name'**
  String get tagName;

  /// Label for tag type selection
  ///
  /// In en, this message translates to:
  /// **'Tag Type'**
  String get tagType;

  /// Label for tag color selection
  ///
  /// In en, this message translates to:
  /// **'Tag Color'**
  String get tagColor;

  /// Usage count label
  ///
  /// In en, this message translates to:
  /// **'used'**
  String get usageCount;

  /// All filter option
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// Confirm button label
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// Title for sync settings section
  ///
  /// In en, this message translates to:
  /// **'Sync Settings'**
  String get syncSettings;

  /// Label for server URL input
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get serverUrl;

  /// Button text to start sync
  ///
  /// In en, this message translates to:
  /// **'Start Sync'**
  String get startSync;

  /// Label showing sync is in progress
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get syncing;

  /// Button text to reset sync settings
  ///
  /// In en, this message translates to:
  /// **'Reset Sync'**
  String get resetSyncSettings;

  /// Message shown when sync settings are reset
  ///
  /// In en, this message translates to:
  /// **'Sync settings have been reset'**
  String get syncSettingsReset;

  /// Label for last sync result
  ///
  /// In en, this message translates to:
  /// **'Last Sync Result'**
  String get lastSyncResult;

  /// Title for reset all settings section
  ///
  /// In en, this message translates to:
  /// **'Reset All Settings'**
  String get resetAllSettings;

  /// Description for reset all settings
  ///
  /// In en, this message translates to:
  /// **'Restore all settings to default values'**
  String get resetAllSettingsDescription;

  /// Confirmation message when resetting all settings
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to reset all settings to default values? This action cannot be undone.'**
  String get resetAllSettingsConfirm;

  /// Success message when settings are reset
  ///
  /// In en, this message translates to:
  /// **'All settings have been reset to default'**
  String get settingsResetSuccess;

  /// Title for auto sync toggle
  ///
  /// In en, this message translates to:
  /// **'Auto Sync'**
  String get autoSync;

  /// Description for auto sync feature
  ///
  /// In en, this message translates to:
  /// **'Automatically sync data when app starts'**
  String get autoSyncDescription;

  /// Prompt when user tries to sync without logging in
  ///
  /// In en, this message translates to:
  /// **'Please login first to sync'**
  String get syncRequiresLogin;

  /// Label for last sync time
  ///
  /// In en, this message translates to:
  /// **'Last Sync'**
  String get lastSync;

  /// Title for conflict resolution dialog
  ///
  /// In en, this message translates to:
  /// **'Resolve Conflict'**
  String get resolveConflict;

  /// Label for entity type
  ///
  /// In en, this message translates to:
  /// **'Entity Type'**
  String get entityType;

  /// Label for local version
  ///
  /// In en, this message translates to:
  /// **'Local Version'**
  String get localVersion;

  /// Label for server version
  ///
  /// In en, this message translates to:
  /// **'Server Version'**
  String get serverVersion;

  /// Label for local data
  ///
  /// In en, this message translates to:
  /// **'Local Data'**
  String get localData;

  /// Label for server data
  ///
  /// In en, this message translates to:
  /// **'Server Data'**
  String get serverData;

  /// Label for modified time
  ///
  /// In en, this message translates to:
  /// **'Modified At'**
  String get modifiedAt;

  /// Title for resolve choice section
  ///
  /// In en, this message translates to:
  /// **'Which version would you like to keep?'**
  String get resolveChoice;

  /// Option to keep local version
  ///
  /// In en, this message translates to:
  /// **'Keep Local Version'**
  String get keepLocalVersion;

  /// Description for keeping local version
  ///
  /// In en, this message translates to:
  /// **'Use the version saved on this device'**
  String get keepLocalVersionDesc;

  /// Option to keep server version
  ///
  /// In en, this message translates to:
  /// **'Keep Server Version'**
  String get keepServerVersion;

  /// Description for keeping server version
  ///
  /// In en, this message translates to:
  /// **'Use the version from the server'**
  String get keepServerVersionDesc;

  /// Action to resolve conflict
  ///
  /// In en, this message translates to:
  /// **'Resolve'**
  String get resolve;

  /// Warning title when too much data downloaded on web
  ///
  /// In en, this message translates to:
  /// **'Large Amount of Data'**
  String get largeDataWarningTitle;

  /// Warning message when too much data downloaded on web
  ///
  /// In en, this message translates to:
  /// **'A large amount of data was synced. For a better experience, please download the desktop or mobile app.'**
  String get largeDataWarningMessage;

  /// Button to dismiss large data warning
  ///
  /// In en, this message translates to:
  /// **'I Understand'**
  String get largeDataWarningConfirm;

  /// Text shown when pomodoro timer ends
  ///
  /// In en, this message translates to:
  /// **'TIME\'S UP!'**
  String get timesUp;

  /// Button label to stop alarm
  ///
  /// In en, this message translates to:
  /// **'STOP ALARM'**
  String get stopAlarm;

  /// Text shown when dragging task to make it main task
  ///
  /// In en, this message translates to:
  /// **'Release to main task'**
  String get dropToMainTask;

  /// Message shown when sync timestamp is reset
  ///
  /// In en, this message translates to:
  /// **'Sync timestamp reset, next sync will be full sync'**
  String get syncTimestampReset;

  /// Button label for full sync
  ///
  /// In en, this message translates to:
  /// **'Full Sync'**
  String get fullSync;

  /// Title for edit todo dialog
  ///
  /// In en, this message translates to:
  /// **'Edit Todo'**
  String get editTodo;

  /// Task entity type name
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get entityTodo;

  /// Focus record entity type name
  ///
  /// In en, this message translates to:
  /// **'Focus Record'**
  String get entityFocusRecord;

  /// Habit entity type name
  ///
  /// In en, this message translates to:
  /// **'Habit'**
  String get entityHabit;

  /// Habit log entity type name
  ///
  /// In en, this message translates to:
  /// **'Habit Log'**
  String get entityHabitLog;

  /// Tag entity type name
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get entityTag;

  /// Tag relation entity type name
  ///
  /// In en, this message translates to:
  /// **'Tag Relation'**
  String get entityTagRelation;

  /// The title for add todo dialog
  ///
  /// In en, this message translates to:
  /// **'Add Todo'**
  String get addTodoTitle;

  /// No description provided for @taskPlanning.
  ///
  /// In en, this message translates to:
  /// **'Task Planning'**
  String get taskPlanning;

  /// No description provided for @trayShowWindow.
  ///
  /// In en, this message translates to:
  /// **'Show Main Window'**
  String get trayShowWindow;

  /// No description provided for @trayExitApp.
  ///
  /// In en, this message translates to:
  /// **'Quit App'**
  String get trayExitApp;

  /// No description provided for @focusFloatingMode.
  ///
  /// In en, this message translates to:
  /// **'Floating Window Mode'**
  String get focusFloatingMode;

  /// No description provided for @focusFloatingDescription.
  ///
  /// In en, this message translates to:
  /// **'Show only the countdown and start/pause button in a tiny always-on-top square window. Drag the bottom-right corner to enlarge it for the task, title and status, or drag anywhere blank to move it. An in-app draggable card is used where native windows are unavailable.'**
  String get focusFloatingDescription;

  /// No description provided for @focusFloatingTitle.
  ///
  /// In en, this message translates to:
  /// **'Focus Widget'**
  String get focusFloatingTitle;

  /// No description provided for @focusFloatingNoTask.
  ///
  /// In en, this message translates to:
  /// **'No task bound'**
  String get focusFloatingNoTask;

  /// No description provided for @focusFloatingNoTaskHint.
  ///
  /// In en, this message translates to:
  /// **'Free focus · pick a task on the Pomodoro page'**
  String get focusFloatingNoTaskHint;

  /// No description provided for @focusFloatingStatusFocusing.
  ///
  /// In en, this message translates to:
  /// **'Focusing'**
  String get focusFloatingStatusFocusing;

  /// No description provided for @focusFloatingStatusBreak.
  ///
  /// In en, this message translates to:
  /// **'On break'**
  String get focusFloatingStatusBreak;

  /// No description provided for @focusFloatingStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get focusFloatingStatusPaused;

  /// No description provided for @focusFloatingStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to focus'**
  String get focusFloatingStatusReady;

  /// No description provided for @focusFloatingStatusFinished.
  ///
  /// In en, this message translates to:
  /// **'Time\'s up'**
  String get focusFloatingStatusFinished;

  /// No description provided for @focusFloatingOpenPomodoro.
  ///
  /// In en, this message translates to:
  /// **'Open Pomodoro'**
  String get focusFloatingOpenPomodoro;

  /// No description provided for @focusFloatingShow.
  ///
  /// In en, this message translates to:
  /// **'Show floating window'**
  String get focusFloatingShow;

  /// No description provided for @focusFloatingHide.
  ///
  /// In en, this message translates to:
  /// **'Hide floating window'**
  String get focusFloatingHide;

  /// No description provided for @focusFloatingStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get focusFloatingStart;

  /// No description provided for @focusFloatingPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get focusFloatingPause;

  /// No description provided for @focusFloatingResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get focusFloatingResume;

  /// No description provided for @focusFloatingStopPrompt.
  ///
  /// In en, this message translates to:
  /// **'Stop prompt'**
  String get focusFloatingStopPrompt;

  /// No description provided for @focusFloatingResize.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize floating window'**
  String get focusFloatingResize;

  /// No description provided for @trayOpenMainWindow.
  ///
  /// In en, this message translates to:
  /// **'Open Main Window'**
  String get trayOpenMainWindow;

  /// No description provided for @trayOpenFloatingWindow.
  ///
  /// In en, this message translates to:
  /// **'Open Floating Window'**
  String get trayOpenFloatingWindow;

  /// No description provided for @trayCloseFloatingWindow.
  ///
  /// In en, this message translates to:
  /// **'Close Floating Window'**
  String get trayCloseFloatingWindow;

  /// Task label shown in the tray context menu
  ///
  /// In en, this message translates to:
  /// **'Task: {title}'**
  String trayTaskLabel(String title);

  /// No description provided for @dagView.
  ///
  /// In en, this message translates to:
  /// **'DAG'**
  String get dagView;

  /// No description provided for @ganttView.
  ///
  /// In en, this message translates to:
  /// **'Gantt Chart'**
  String get ganttView;

  /// No description provided for @noTasksForPlan.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet. Create a task first to plan it.'**
  String get noTasksForPlan;

  /// No description provided for @manageDependencies.
  ///
  /// In en, this message translates to:
  /// **'Manage Dependencies'**
  String get manageDependencies;

  /// No description provided for @prerequisites.
  ///
  /// In en, this message translates to:
  /// **'Prerequisites'**
  String get prerequisites;

  /// No description provided for @noPrerequisites.
  ///
  /// In en, this message translates to:
  /// **'No prerequisites'**
  String get noPrerequisites;

  /// No description provided for @dependenciesSaved.
  ///
  /// In en, this message translates to:
  /// **'Dependencies saved'**
  String get dependenciesSaved;

  /// No description provided for @dependencyInvalidCycle.
  ///
  /// In en, this message translates to:
  /// **'Cannot save: dependencies cannot form a cycle'**
  String get dependencyInvalidCycle;

  /// No description provided for @dependencyBlocked.
  ///
  /// In en, this message translates to:
  /// **'Waiting for prerequisites'**
  String get dependencyBlocked;

  /// No description provided for @dependencyReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get dependencyReady;

  /// No description provided for @scheduledTasks.
  ///
  /// In en, this message translates to:
  /// **'Scheduled tasks'**
  String get scheduledTasks;

  /// No description provided for @unscheduledTasks.
  ///
  /// In en, this message translates to:
  /// **'Unscheduled tasks'**
  String get unscheduledTasks;

  /// No description provided for @noScheduledTasksForDay.
  ///
  /// In en, this message translates to:
  /// **'Nothing scheduled for this day'**
  String get noScheduledTasksForDay;

  /// No description provided for @todayLabel.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get todayLabel;

  /// No description provided for @previousDay.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get previousDay;

  /// No description provided for @nextDay.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get nextDay;

  /// No description provided for @taskPlanningHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a node for details and focus/complete actions, or right-click for quick actions. Completing prerequisites unblocks dependents.'**
  String get taskPlanningHint;

  /// No description provided for @aiAgent.
  ///
  /// In en, this message translates to:
  /// **'AI Task Agent'**
  String get aiAgent;

  /// No description provided for @aiBreakdown.
  ///
  /// In en, this message translates to:
  /// **'AI Breakdown & Schedule'**
  String get aiBreakdown;

  /// No description provided for @aiDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Breakdown & Time Blocks'**
  String get aiDialogTitle;

  /// No description provided for @aiTaskLabel.
  ///
  /// In en, this message translates to:
  /// **'Task to break down'**
  String get aiTaskLabel;

  /// No description provided for @aiStartTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Start scheduling at'**
  String get aiStartTimeLabel;

  /// No description provided for @aiBlockSizeLabel.
  ///
  /// In en, this message translates to:
  /// **'Max minutes per block'**
  String get aiBlockSizeLabel;

  /// No description provided for @aiInstructionLabel.
  ///
  /// In en, this message translates to:
  /// **'Extra instructions (optional)'**
  String get aiInstructionLabel;

  /// No description provided for @aiInstructionHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. research first, then implement, then verify'**
  String get aiInstructionHint;

  /// No description provided for @aiGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate Plan'**
  String get aiGenerate;

  /// No description provided for @aiRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get aiRegenerate;

  /// No description provided for @aiApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to Tasks'**
  String get aiApply;

  /// No description provided for @aiLoading.
  ///
  /// In en, this message translates to:
  /// **'AI is breaking down and scheduling...'**
  String get aiLoading;

  /// No description provided for @aiNoApiKey.
  ///
  /// In en, this message translates to:
  /// **'Configure an AI API key in Settings first'**
  String get aiNoApiKey;

  /// No description provided for @aiSummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get aiSummary;

  /// No description provided for @aiPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan Preview'**
  String get aiPreviewTitle;

  /// No description provided for @blockLabel.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get blockLabel;

  /// No description provided for @aiSelectTaskFirst.
  ///
  /// In en, this message translates to:
  /// **'Select a task first'**
  String get aiSelectTaskFirst;

  /// No description provided for @aiNoTasksToPlan.
  ///
  /// In en, this message translates to:
  /// **'No incomplete tasks to break down'**
  String get aiNoTasksToPlan;

  /// No description provided for @completionPromptMode.
  ///
  /// In en, this message translates to:
  /// **'Completion Prompt'**
  String get completionPromptMode;

  /// No description provided for @promptSystemNotification.
  ///
  /// In en, this message translates to:
  /// **'System Notification'**
  String get promptSystemNotification;

  /// No description provided for @promptForcedStop.
  ///
  /// In en, this message translates to:
  /// **'Forced Stop Prompt'**
  String get promptForcedStop;

  /// No description provided for @promptForcedStopTitle.
  ///
  /// In en, this message translates to:
  /// **'Time is up — stop and take a break'**
  String get promptForcedStopTitle;

  /// No description provided for @promptForcedStopBody.
  ///
  /// In en, this message translates to:
  /// **'This phase has ended. Acknowledge to stop the prompt and continue.'**
  String get promptForcedStopBody;

  /// No description provided for @promptForcedStopAcknowledge.
  ///
  /// In en, this message translates to:
  /// **'Stop Prompt & Continue'**
  String get promptForcedStopAcknowledge;

  /// No description provided for @desktopAndBackground.
  ///
  /// In en, this message translates to:
  /// **'Desktop & Background'**
  String get desktopAndBackground;

  /// No description provided for @runInBackground.
  ///
  /// In en, this message translates to:
  /// **'Keep Running in Background'**
  String get runInBackground;

  /// No description provided for @runInBackgroundDescription.
  ///
  /// In en, this message translates to:
  /// **'Hide to system tray when closing so timers and notifications keep running'**
  String get runInBackgroundDescription;

  /// No description provided for @backgroundUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Desktop background tray is not supported on this platform'**
  String get backgroundUnsupported;

  /// No description provided for @aiSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Settings'**
  String get aiSettingsTitle;

  /// No description provided for @aiProviderLabel.
  ///
  /// In en, this message translates to:
  /// **'AI Provider'**
  String get aiProviderLabel;

  /// No description provided for @aiProviderClaude.
  ///
  /// In en, this message translates to:
  /// **'Claude'**
  String get aiProviderClaude;

  /// No description provided for @aiProviderOpenAI.
  ///
  /// In en, this message translates to:
  /// **'OpenAI Compatible'**
  String get aiProviderOpenAI;

  /// No description provided for @aiApiKey.
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get aiApiKey;

  /// No description provided for @aiBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'API Base URL'**
  String get aiBaseUrl;

  /// No description provided for @aiModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get aiModel;

  /// No description provided for @aiConfigSaved.
  ///
  /// In en, this message translates to:
  /// **'AI settings saved'**
  String get aiConfigSaved;

  /// No description provided for @aiNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get aiNotConfigured;

  /// No description provided for @aiKeyDialogHint.
  ///
  /// In en, this message translates to:
  /// **'Enter API key'**
  String get aiKeyDialogHint;

  /// Number of subtasks created from an AI plan
  ///
  /// In en, this message translates to:
  /// **'Created {count} scheduled subtasks'**
  String aiApplied(int count);

  /// AI planning failure message
  ///
  /// In en, this message translates to:
  /// **'AI planning failed: {error}'**
  String aiError(String error);

  /// No description provided for @dagScopeAll.
  ///
  /// In en, this message translates to:
  /// **'All tasks'**
  String get dagScopeAll;

  /// No description provided for @dagScopeMain.
  ///
  /// In en, this message translates to:
  /// **'Main tasks only'**
  String get dagScopeMain;

  /// No description provided for @dagHideCompleted.
  ///
  /// In en, this message translates to:
  /// **'Hide completed'**
  String get dagHideCompleted;

  /// No description provided for @dagShowCompleted.
  ///
  /// In en, this message translates to:
  /// **'Show completed'**
  String get dagShowCompleted;

  /// No description provided for @dagFitView.
  ///
  /// In en, this message translates to:
  /// **'Fit view'**
  String get dagFitView;

  /// No description provided for @dagFocusInGraph.
  ///
  /// In en, this message translates to:
  /// **'View in DAG'**
  String get dagFocusInGraph;

  /// No description provided for @dependentTasks.
  ///
  /// In en, this message translates to:
  /// **'Dependents'**
  String get dependentTasks;

  /// Number of incomplete prerequisite tasks for a DAG node
  ///
  /// In en, this message translates to:
  /// **'{count} prerequisites left'**
  String remainingPrerequisites(int count);

  /// No description provided for @dagSubtaskBadge.
  ///
  /// In en, this message translates to:
  /// **'Subtask'**
  String get dagSubtaskBadge;

  /// No description provided for @markIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Mark incomplete'**
  String get markIncomplete;
}

class _APPi18nDelegate extends LocalizationsDelegate<APPi18n> {
  const _APPi18nDelegate();

  @override
  Future<APPi18n> load(Locale locale) {
    return SynchronousFuture<APPi18n>(lookupAPPi18n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_APPi18nDelegate old) => false;
}

APPi18n lookupAPPi18n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return APPi18nEn();
    case 'zh':
      return APPi18nZh();
  }

  throw FlutterError(
    'APPi18n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
