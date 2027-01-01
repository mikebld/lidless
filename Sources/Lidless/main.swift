if CommandLine.arguments.contains(SleepOverrideWatchdog.argument) {
    SleepOverrideWatchdog.runUntilParentExits()
} else {
    LidlessApp.main()
}
