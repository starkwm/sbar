import AppKit
import Foundation
import Observation

@MainActor @Observable
final class ProviderRuntime {
  private(set) var sharedValues: [ItemType: String] = [:] {
    didSet {
      for (key, value) in sharedValues where oldValue[key] != value {
        onValueChange?(key.rawValue, value)
      }

      for item in refreshItems
      where item.type != .datetime && item.type != .countdown
        && (item.refresh?.mode == .event || itemSnapshots[item.id] == nil)
      { capture(item) }
    }
  }

  private(set) var itemValues: [String: String] = [:] {
    didSet {
      for (key, value) in itemValues where oldValue[key] != value { onValueChange?(key, value) }
    }
  }

  @ObservationIgnored var onValueChange: ((String, String) -> Void)?

  private(set) var currentDate = Date() {
    didSet {
      for item in refreshItems
      where item.refresh?.mode == .event && (item.type == .datetime || item.type == .countdown) {
        capture(item)
      }
    }
  }

  private(set) var itemSnapshots: [String: String] = [:]
  private(set) var weatherStates: [WeatherLocation: WeatherState] = [:]
  private(set) var diskStates: [String: DiskState] = [:]
  private(set) var pluginStates: [String: CommandState] = [:]
  private(set) var commandStates: [String: CommandState] = [:]
  private(set) var widgetStates: [ItemType: WidgetState] = [:]
  private(set) var widgetSnapshots: [String: WidgetState] = [:]
  private(set) var frontApplication: FrontApplicationState?
  private(set) var applicationSnapshots: [String: FrontApplicationState] = [:]
  private(set) var itemDates: [String: Date] = [:]

  var pomodoroSoundError: String? { pomodoro.soundError }
  var pomodoroState: PomodoroState? {
    guard case .pomodoro(let state) = widgetStates[.pomodoro] else { return nil }
    return state
  }

  @ObservationIgnored private var weatherItems: [Item] = []
  @ObservationIgnored private let weather: WeatherProvider
  @ObservationIgnored private var diskItems: [String: String] = [:]
  @ObservationIgnored private var refreshItems: [Item] = []
  @ObservationIgnored private var refreshTask: Task<Void, Never>?
  @ObservationIgnored private var lastRefresh: [String: Date] = [:]

  @ObservationIgnored private let application = FrontApplicationProvider()
  @ObservationIgnored private let battery = BatteryProvider()
  @ObservationIgnored private let volume = VolumeProvider()
  @ObservationIgnored private let network = NetworkProvider()
  @ObservationIgnored private let mail: MailProvider
  @ObservationIgnored private let reminders: RemindersProvider
  @ObservationIgnored private var reminderItems: [Item] = []
  @ObservationIgnored private let calendar: CalendarProvider
  @ObservationIgnored private let pomodoro: PomodoroProvider
  @ObservationIgnored private let keepAwake: KeepAwakeProvider

  @ObservationIgnored private var agentSettings:
    [(settings: AgentActivityConfiguration, usesElapsed: Bool)] = []
  @ObservationIgnored let agents = AgentActivityStore()
  @ObservationIgnored private var agentTask: Task<Void, Never>?
  @ObservationIgnored private let vpn: VPNProvider
  @ObservationIgnored private let bluetooth: BluetoothProvider
  @ObservationIgnored private let audioDevice: AudioDeviceProvider
  @ObservationIgnored private let privacy: PrivacyProvider
  @ObservationIgnored private let inputSource: InputSourceProvider
  @ObservationIgnored private let thermal: ThermalProvider
  @ObservationIgnored private let microphone: MicrophoneProvider
  @ObservationIgnored private let media = MediaProvider()
  @ObservationIgnored private let aerospace: AerospaceProvider
  @ObservationIgnored private var aerospaceCaptures = Set<String>()
  @ObservationIgnored private let spaces: SpacesProvider
  @ObservationIgnored private(set) var spacesState: SpacesState?
  @ObservationIgnored private var samplingTask: Task<Void, Never>?

  @ObservationIgnored private var commandTasks: [String: Task<Void, Never>] = [:]

  @ObservationIgnored private let pluginRestartSleep: @MainActor (Duration) async throws -> Void
  @ObservationIgnored private var pluginItems: [Item] = []
  @ObservationIgnored private var pluginTasks: [String: Task<Void, Never>] = [:]
  @ObservationIgnored private var pluginInputs: [String: PluginMailbox] = [:]
  @ObservationIgnored private var pluginGenerations: [String: UUID] = [:]
  @ObservationIgnored private var pluginHadOutput: [String: Bool] = [:]

  @ObservationIgnored private let yabai: YabaiProvider
  @ObservationIgnored private var yabaiCaptures = Set<String>()
  @ObservationIgnored private var commandItems: [Item] = []
  @ObservationIgnored private var activeTypes: Set<ItemType> = []
  @ObservationIgnored private let metrics = SystemMetricsSampler()

  init(
    aerospace: AerospaceProvider = AerospaceProvider(),
    yabai: YabaiProvider = YabaiProvider(),
    spaces: SpacesProvider = SpacesProvider(),
    mail: MailProvider = MailProvider(),
    calendar: CalendarProvider = CalendarProvider(),
    reminders: RemindersProvider = RemindersProvider(),
    pomodoro: PomodoroProvider = PomodoroProvider(),
    keepAwake: KeepAwakeProvider = KeepAwakeProvider(),
    weather: WeatherProvider = WeatherProvider(),
    vpn: VPNProvider = VPNProvider(),
    bluetooth: BluetoothProvider = BluetoothProvider(),
    audioDevice: AudioDeviceProvider = AudioDeviceProvider(),
    privacy: PrivacyProvider = PrivacyProvider(),
    inputSource: InputSourceProvider = InputSourceProvider(),
    thermal: ThermalProvider = ThermalProvider(),
    microphone: MicrophoneProvider = MicrophoneProvider(),
    pluginRestartSleep: @escaping @MainActor (Duration) async throws -> Void = {
      try await Task.sleep(for: $0)
    }
  ) {
    self.aerospace = aerospace
    self.yabai = yabai
    self.spaces = spaces
    self.mail = mail
    self.calendar = calendar
    self.reminders = reminders
    self.pomodoro = pomodoro
    self.keepAwake = keepAwake
    self.weather = weather
    self.vpn = vpn
    self.bluetooth = bluetooth
    self.audioDevice = audioDevice
    self.privacy = privacy
    self.inputSource = inputSource
    self.thermal = thermal
    self.microphone = microphone
    self.pluginRestartSleep = pluginRestartSleep
  }

  func startObservingSpaces(onChange: @escaping () -> Void) {
    guard spacesState == nil else { return }

    spaces.start { [weak self] state in
      guard let self, self.spacesState != state else { return }

      self.spacesState = state
      if self.activeTypes.contains(.spaces) {
        self.updateWidgetState(.spaces(state), for: .spaces)
      }
      onChange()
    }
  }

  func configure(_ configuration: Configuration) {
    let items = configuration.items.active
    let disks = Dictionary(
      uniqueKeysWithValues: items.filter { $0.type == .disk }.map {
        ($0.id, ($0.disk ?? DiskConfiguration()).resolvedPath)
      }
    )
    diskItems = disks
    diskStates = diskStates.filter { disks.values.contains($0.key) }
    configureAgents(items.filter { $0.type == .agentActivity })
    configureWeather(items.filter { $0.type == .weather })
    configureRefresh(items)
    if items.contains(where: { $0.type == .pomodoro }),
      let settings = try? PomodoroConfiguration.resolve(items)
    {
      pomodoro.configure(settings) { [weak self] in
        self?.updateWidgetState(.pomodoro($0), for: .pomodoro)
      }
    }
    if items.contains(where: { $0.type == .keepAwake }),
      let settings = try? KeepAwakeConfiguration.resolve(items)
    {
      keepAwake.configure(settings) { [weak self] in
        self?.updateWidgetState(.keepAwake($0), for: .keepAwake)
      }
    }
    configureReminders(items.filter { $0.type == .reminders })
    configurePlugins(items.filter { $0.type == .plugin })
    configureCommands(items.filter { $0.type == .command })

    let requested = Set(items.map(\.type)).subtracting([
      .command, .plugin, .text, .spacer, .divider, .group, .popup,
    ])
    let mailInterval =
      items
      .filter { $0.type == .mail }
      .map { ($0.mail ?? MailConfiguration()).resolvedPollInterval }
      .min()
    let calendarLookahead =
      items
      .filter { $0.type == .calendar }
      .map { ($0.calendar ?? CalendarConfiguration()).resolvedLookaheadDays }
      .max()

    if let mailInterval {
      let interval = Duration.seconds(mailInterval)

      if !activeTypes.contains(.mail) || mail.interval != interval {
        mail.start(interval: interval) { [weak self] in
          self?.updateWidgetState(.mail($0), for: .mail)
        }
      }
    }

    if let calendarLookahead,
      !activeTypes.contains(.calendar) || calendar.lookaheadDays != calendarLookahead
    {
      calendar.start(lookaheadDays: calendarLookahead) { [weak self] in
        self?.updateWidgetState(.calendar($0), for: .calendar)
      }
    }

    guard requested != activeTypes else { return }

    let added = requested.subtracting(activeTypes)
    let removed = activeTypes.subtracting(requested)
    stopNative(removed)
    activeTypes = requested

    if added.contains(.frontApplication) {
      application.start { [weak self] in self?.updateFrontApplication($0) }
    }

    if added.contains(.battery) {
      battery.start { [weak self] in self?.updateWidgetState($0, for: .battery) }
    }

    if added.contains(.volume) {
      volume.start { [weak self] in self?.updateWidgetState($0, for: .volume) }
    }

    if added.contains(.bluetooth) {
      bluetooth.start { [weak self] in self?.updateWidgetState(.bluetooth($0), for: .bluetooth) }
    }

    if added.contains(.audioDevice) {
      audioDevice.start { [weak self] in
        self?.updateWidgetState(.audioDevice($0), for: .audioDevice)
      }
    }

    if added.contains(.privacy) {
      privacy.start { [weak self] in self?.updateWidgetState(.privacy($0), for: .privacy) }
    }

    if added.contains(.inputSource) {
      inputSource.start { [weak self] in
        self?.updateWidgetState(.inputSource($0), for: .inputSource)
      }
    }

    if added.contains(.thermal) {
      thermal.start { [weak self] in self?.updateWidgetState(.thermal($0), for: .thermal) }
    }

    if added.contains(.microphone) {
      microphone.start { [weak self] in
        self?.updateWidgetState(.microphone($0), for: .microphone)
      }
    }

    if added.contains(.vpn) {
      vpn.start { [weak self] in self?.updateWidgetState(.vpn($0), for: .vpn) }
    }

    if added.contains(.network) {
      network.start { [weak self] network in
        self?.updateWidgetState(network, for: .network)
      }
    }

    if added.contains(.media) {
      media.start { [weak self] in self?.updateWidgetState(.media($0), for: .media) }
    }

    if added.contains(.spaces), let spacesState {
      updateWidgetState(.spaces(spacesState), for: .spaces)
    }

    if added.contains(.aerospace) {
      aerospace.start { [weak self] state in
        guard let self else { return }

        self.updateWidgetState(.aerospace(state), for: .aerospace)

        for item in self.refreshItems where self.aerospaceCaptures.contains(item.id) {
          self.capture(item)
        }

        self.aerospaceCaptures.removeAll()
      }
    }

    if added.contains(.yabai) {
      yabai.start { [weak self] state in
        guard let self else { return }

        self.updateWidgetState(.yabai(state), for: .yabai)

        for item in self.refreshItems where self.yabaiCaptures.contains(item.id) {
          self.capture(item)
        }

        self.yabaiCaptures.removeAll()
      }
    }

    let samplingTypes: Set<ItemType> = [.cpu, .memory, .disk, .throughput, .datetime, .countdown]
    guard !added.union(removed).isDisjoint(with: samplingTypes) else { return }

    samplingTask?.cancel()
    samplingTask = nil

    let sampled = activeTypes.intersection([.cpu, .memory, .disk, .throughput])
    let needsClock = !activeTypes.isDisjoint(with: [.datetime, .countdown])

    if added.contains(.throughput) {
      updateWidgetState(.throughput(ThroughputState()), for: .throughput)
    }
    if added.contains(.memory) { updateWidgetState(.memory(MemoryState()), for: .memory) }
    if added.contains(.cpu) { updateWidgetState(.cpu(CPUState()), for: .cpu) }
    if !sampled.isEmpty || needsClock {
      samplingTask = Task { [weak self, metrics] in
        await metrics.resetBaselines(for: added)
        var tick = 0

        while !Task.isCancelled {
          if needsClock { self?.currentDate = Date() }
          if !needsClock || tick % 2 == 0, !sampled.isEmpty {
            let paths = Set(self?.diskItems.values.map { $0 } ?? [])
            let snapshot = await metrics.sample(sampled, diskPaths: paths)
            guard !Task.isCancelled else { return }

            if let cpu = snapshot.cpu { self?.updateWidgetState(.cpu(cpu), for: .cpu) }
            if let memory = snapshot.memory {
              self?.updateWidgetState(.memory(memory), for: .memory)
            }

            self?.updateDiskStates(snapshot.disks)

            if let throughput = snapshot.throughput {
              self?.updateWidgetState(.throughput(throughput), for: .throughput)
            }
          }

          tick += 1

          do { try await Task.sleep(for: .seconds(needsClock ? 1 : 2)) } catch { return }
        }
      }
    }
  }

  func presentation(for item: Item, displayUUID: String? = nil) -> WidgetPresentation? {
    var presentation: WidgetPresentation?
    var values: [String: String] = [:]
    var entries: [[String: String]] = []

    if item.type == .plugin || item.type == .command {
      let current = item.type == .plugin ? pluginStates[item.id] : commandStates[item.id]
      let state = current ?? CommandState()
      presentation = state.presentation(for: item)
      values = ["status": String(describing: state.status), "error": state.error ?? ""]
    } else if item.type == .countdown {
      let state = item.countdownState(at: itemDates[item.id] ?? currentDate)
      presentation = state?.presentation(for: item)
      values = state?.textValues(for: item) ?? [:]
    } else {
      let state: WidgetState?

      if item.type == .weather {
        let current = item.weather.flatMap { weatherStates[$0.location] } ?? WeatherState()
        state =
          item.refresh == nil ? .weather(current) : widgetSnapshots[item.id] ?? .weather(current)
      } else if item.type == .disk {
        state =
          item.refresh == nil
          ? .disk(diskStates[(item.disk ?? DiskConfiguration()).resolvedPath] ?? DiskState())
          : widgetSnapshots[item.id] ?? .disk(DiskState())
      } else if item.type == .reminders {
        state =
          item.refresh == nil
          ? widgetStates[.reminders] ?? .reminders(RemindersState())
          : widgetSnapshots[item.id] ?? .reminders(RemindersState())
      } else if item.type == .calendar {
        state =
          item.refresh == nil
          ? widgetStates[.calendar] ?? .calendar(CalendarState())
          : widgetSnapshots[item.id] ?? .calendar(CalendarState())
      } else {
        state = item.refresh == nil ? widgetStates[item.type] : widgetSnapshots[item.id]
      }

      presentation = (state ?? (item.type == .throughput ? .throughput(ThroughputState()) : nil))?
        .presentation(for: item, displayUUID: displayUUID)

      if [.spaces, .aerospace, .yabai, .throughput].contains(item.type), let presentation {
        return presentation
      }

      if item.text != nil {
        values = presentation?.templateValues ?? state?.textValues(for: item) ?? [:]
        if case .agentActivity(let activity) = state {
          entries =
            activity.selected(item.agentActivity ?? AgentActivityConfiguration()).textEntries
        } else {
          entries = state?.textEntries(for: item) ?? []
        }

        if item.type == .vpn || item.type == .bluetooth { values["total"] = String(entries.count) }
      }
    }

    guard let source = item.text else { return presentation }

    let fallback: String

    switch item.type {
    case .datetime:
      fallback = DateTimeFormatter.string(
        itemDates[item.id] ?? currentDate,
        format: item.format,
        dateStyle: item.dateStyle,
        timeStyle: item.timeStyle,
        timeZone: item.resolvedTimeZone
      )
    case .frontApplication:
      let name = itemSnapshots[item.id] ?? sharedValues[.frontApplication] ?? ""
      values["name"] = name
      fallback = name
    case .text: fallback = ""
    case .group, .popup: fallback = item.id
    default: fallback = itemSnapshots[item.id] ?? sharedValues[item.type] ?? "—"
    }

    var resolved =
      presentation
      ?? WidgetPresentation(text: fallback, symbol: item.symbol, accessibilityLabel: fallback)
    values["value"] = resolved.text
    values["id"] = item.id
    guard
      let template = try? TextTemplate(
        source,
        fields: TextTemplate.fields(for: item.type),
        allowedValues: TextTemplate.allowedValues(for: item.type)
      )
    else {
      return resolved
    }

    let runs = template.renderRuns(values, entries: entries)
    resolved.text = runs.map(\.text).joined()

    if template.containsSymbol && !runs.contains(where: \.symbol) { resolved.symbol = nil }
    if presentation == nil { resolved.accessibilityLabel = resolved.text }

    resolved.segments = []

    return resolved
  }

  func isVisible(_ item: Item, displayUUID: String? = nil) -> Bool {
    guard item.enabled, presentation(for: item, displayUUID: displayUUID)?.hidden != true else {
      return false
    }

    if item.type == .group {
      return (item.children ?? []).contains { isVisible($0, displayUUID: displayUUID) }
    }

    return true
  }

  func applicationIcon(for item: Item) -> NSImage? {
    guard item.type == .frontApplication, item.frontApplication?.showIcon == true else {
      return nil
    }

    if let source = item.text,
      let template = try? TextTemplate(source, fields: TextTemplate.fields(for: item.type)),
      template.containsSymbol
    {
      let name = itemSnapshots[item.id] ?? sharedValues[.frontApplication] ?? ""
      guard
        template.renderRuns(["id": item.id, "name": name, "value": name]).contains(where: \.symbol)
      else { return nil }
    }

    return (item.refresh == nil ? frontApplication : applicationSnapshots[item.id])?.icon
  }

  func updateFrontApplication(_ state: FrontApplicationState) {
    frontApplication = state
    updateSharedValues([.frontApplication: state.name])

    for item in refreshItems
    where item.type == .frontApplication
      && (item.refresh?.mode == .event || applicationSnapshots[item.id] == nil)
    {
      capture(item)
    }
  }

  func updateReminders(_ state: RemindersState) {
    widgetStates[.reminders] = .reminders(state)
    for item in reminderItems {
      // Errors must not leave a manually captured task looking current.
      if item.refresh == nil {
        updateItemValue(state.textValues(settings: item.reminders)["value"]!, for: item.id)
      } else if item.refresh?.mode == .event || widgetSnapshots[item.id] == nil
        || (state.access != .loading && !state.selection(settings: item.reminders).status.available)
      {
        capture(item)
      }
    }
  }

  func updateWidgetState(_ state: WidgetState, for type: ItemType) {
    guard widgetStates[type] != state else { return }

    widgetStates[type] = state
    updateSharedValues([type: state.text])

    for item in refreshItems
    where item.type == type
      && (item.refresh?.mode == .event || widgetSnapshots[item.id] == nil)
    {
      capture(item)
    }
  }

  func updateDiskStates(_ states: [String: DiskState]) {
    let previous = diskStates
    diskStates = states.filter { diskItems.values.contains($0.key) }

    for (id, path) in diskItems {
      let state = diskStates[path] ?? DiskState()

      if previous[path] != state { onValueChange?(id, state.text) }
    }
    for item in refreshItems
    where item.type == .disk
      && (item.refresh?.mode == .event || widgetSnapshots[item.id] == nil)
    {
      capture(item)
    }
  }

  func updateSharedValues(_ values: [ItemType: String]) {
    guard values.contains(where: { sharedValues[$0.key] != $0.value }) else { return }

    sharedValues.merge(values) { _, new in new }
  }

  func updateItemValue(_ value: String, for id: String) {
    guard itemValues[id] != value else { return }

    itemValues[id] = value
  }

  func trigger(_ event: String, value: JSONValue? = nil) {
    for item in refreshItems where item.id == event || item.refresh?.event == event {
      if item.type == .aerospace {
        aerospaceCaptures.insert(item.id)
        aerospace.requestRefresh()
      } else if item.type == .yabai {
        yabaiCaptures.insert(item.id)
        yabai.requestRefresh()
      } else {
        capture(item)
      }
    }

    for input in pluginInputs.values { input.send(PluginInput(event: event, value: value)) }

    for item in commandItems
    where item.refresh?.event == event || item.id == event {
      startCommand(item, coalesce: true)
    }
  }

  @discardableResult
  func controlPomodoro(_ operation: PomodoroOperation) throws -> PomodoroState {
    try pomodoro.perform(operation)
  }

  func controlKeepAwake(_ request: KeepAwakeRequest) throws -> KeepAwakeState {
    try keepAwake.perform(request)
  }

  /// Reads or changes the default input; `nil` only reads. Works without a microphone item.
  @discardableResult
  func controlMicrophone(_ operation: MicrophoneOperation?) throws -> MicrophoneState {
    guard let operation else { return microphone.current() }

    return try microphone.perform(operation)
  }

  func controlInputSource(_ operation: InputSourceOperation) throws {
    try inputSource.perform(operation)
  }

  func publishAgents(now: Date = Date()) {
    let next = agents.snapshot(now: now).selected(anyOf: agentSettings.map(\.settings))
    if case .agentActivity(let current) = widgetStates[.agentActivity],
      current.entries == next.entries,
      agentSettings.allSatisfy({ settings, usesElapsed in
        let entries = next.selected(settings).entries
        guard entries == current.selected(settings).entries else { return false }
        return !usesElapsed || entries.allSatisfy { current.elapsed($0) == next.elapsed($0) }
      })
    {
      return
    }
    updateWidgetState(.agentActivity(next), for: .agentActivity)
  }

  private func configureAgents(_ items: [Item]) {
    agentSettings = items.map { item in
      let template = item.text.flatMap {
        try? TextTemplate($0, fields: TextTemplate.fields(for: .agentActivity))
      }
      return (
        item.agentActivity ?? AgentActivityConfiguration(), template?.references("elapsed") == true
      )
    }
    if items.isEmpty {
      agentTask?.cancel()
      agentTask = nil
      agents.clear()
      widgetStates[.agentActivity] = nil
      sharedValues[.agentActivity] = nil
      return
    }
    publishAgents()
    guard agentTask == nil else { return }
    agentTask = Task { [weak self] in
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        guard !Task.isCancelled, let self else { return }
        self.publishAgents()
      }
    }
  }

  func stop() {
    spaces.stop()
    spacesState = nil
    configureAgents([])
    refreshTask?.cancel()
    refreshTask = nil
    refreshItems = []

    frontApplication = nil
    sharedValues = [:]
    weather.stop()
    reminderItems = []
    weatherStates = [:]
    weatherItems = []
    diskStates = [:]
    diskItems = [:]
    widgetStates = [:]
    itemValues = [:]
    itemSnapshots = [:]
    widgetSnapshots = [:]
    applicationSnapshots = [:]
    itemDates = [:]
    lastRefresh = [:]

    pluginGenerations = [:]
    pluginStates = [:]
    pluginHadOutput = [:]

    for task in pluginTasks.values { task.cancel() }

    pluginTasks.removeAll()
    pluginInputs.removeAll()
    pluginItems = []

    for task in commandTasks.values { task.cancel() }

    commandTasks.removeAll()
    commandStates = [:]
    commandItems = []

    samplingTask?.cancel()
    samplingTask = nil
    stopNative(activeTypes)
    activeTypes = []
  }

  private func configureWeather(_ items: [Item]) {
    weatherItems = items
    var intervals: [WeatherLocation: Double] = [:]

    for item in items {
      guard let settings = item.weather else { continue }

      intervals[settings.location] = min(
        intervals[settings.location] ?? settings.resolvedPollInterval,
        settings.resolvedPollInterval
      )
    }

    weatherStates = weatherStates.filter { intervals[$0.key] != nil }
    weather.configure(intervals) { [weak self] location, state in
      guard let self else { return }

      let previous = self.weatherStates[location]
      self.weatherStates[location] = state

      for item in self.weatherItems where item.weather?.location == location {
        if previous != state { self.onValueChange?(item.id, state.text) }
        if item.refresh != nil && (item.refresh?.mode == .event || previous?.reading == nil) {
          self.capture(item)
        }
      }
    }
  }

  private func configureRefresh(_ items: [Item]) {
    let requested = items.filter { $0.refresh != nil && $0.type != .command && $0.type != .plugin }
    let previous = Dictionary(uniqueKeysWithValues: refreshItems.map { ($0.id, $0) })
    let unchanged = Set(
      requested.filter { item in
        guard let old = previous[item.id] else { return false }

        return old.type == item.type && old.refresh == item.refresh
          && old.disk?.path == item.disk?.path
          && old.weather?.location == item.weather?.location
          && old.reminders == item.reminders
      }.map(\.id)
    )

    if unchanged.count == requested.count && requested.count == refreshItems.count {
      refreshItems = requested

      return
    }

    refreshItems = requested
    itemSnapshots = itemSnapshots.filter { unchanged.contains($0.key) }
    widgetSnapshots = widgetSnapshots.filter { unchanged.contains($0.key) }
    applicationSnapshots = applicationSnapshots.filter { unchanged.contains($0.key) }
    itemDates = itemDates.filter { unchanged.contains($0.key) }
    lastRefresh = lastRefresh.filter { unchanged.contains($0.key) }
    aerospaceCaptures.formIntersection(unchanged)
    yabaiCaptures.formIntersection(unchanged)

    for item in requested where !unchanged.contains(item.id) { capture(item) }

    guard requested.contains(where: { $0.refresh?.mode == .interval }) else {
      refreshTask?.cancel()
      refreshTask = nil

      return
    }
    guard refreshTask == nil else { return }

    refreshTask = Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }

        for item in self.refreshItems {
          let previous = self.lastRefresh[item.id]

          if item.refresh?.mode == .interval
            && (previous == nil
              || Date().timeIntervalSince(previous ?? .distantPast) >= (item.refresh?.seconds ?? 1))
          {
            self.capture(item)
          }
        }

        do { try await Task.sleep(for: .seconds(1)) } catch { return }
      }
    }
  }

  private func capture(_ item: Item) {
    if item.type == .reminders {
      let state = widgetStates[.reminders] ?? .reminders(RemindersState())
      widgetSnapshots[item.id] = state
      let value = state.textValues(for: item)["value"] ?? "Loading reminders"
      itemSnapshots[item.id] = value
      updateItemValue(value, for: item.id)
      lastRefresh[item.id] = Date()
      return
    }
    if item.type == .weather {
      let state = item.weather.flatMap { weatherStates[$0.location] } ?? WeatherState()
      widgetSnapshots[item.id] = .weather(state)
      itemSnapshots[item.id] = state.text
      lastRefresh[item.id] = Date()

      return
    }
    if item.type == .disk {
      let state = diskStates[(item.disk ?? DiskConfiguration()).resolvedPath] ?? DiskState()
      widgetSnapshots[item.id] = .disk(state)
      itemSnapshots[item.id] = state.text
      lastRefresh[item.id] = Date()

      return
    }
    if item.type == .frontApplication, let frontApplication {
      applicationSnapshots[item.id] = frontApplication
    }
    if let state = widgetStates[item.type] { widgetSnapshots[item.id] = state }
    if let value = sharedValues[item.type] {
      if itemSnapshots[item.id] != value { itemSnapshots[item.id] = value }

      lastRefresh[item.id] = Date()
    }

    if item.type == .datetime || item.type == .countdown {
      itemDates[item.id] = Date()
      lastRefresh[item.id] = Date()
    }
  }

  private func configurePlugins(_ items: [Item]) {
    let previous = Dictionary(uniqueKeysWithValues: pluginItems.map { ($0.id, $0) })
    let ids = Set(items.map(\.id))

    for id in pluginTasks.keys.filter({ !ids.contains($0) }) {
      pluginGenerations[id] = nil
      pluginInputs[id] = nil
      pluginTasks.removeValue(forKey: id)?.cancel()
    }

    pluginItems = items
    pluginStates = pluginStates.filter { ids.contains($0.key) }
    pluginHadOutput = pluginHadOutput.filter { ids.contains($0.key) }

    for item in items where item.plugin?.sameExecution(as: previous[item.id]?.plugin) != true {
      pluginGenerations[item.id] = nil
      pluginInputs[item.id] = nil
      pluginTasks.removeValue(forKey: item.id)?.cancel()
      pluginStates[item.id] = nil
      itemValues[item.id] = nil
      startPlugin(item)
    }
  }

  private func publishPlugin(_ state: CommandState, item: Item) {
    pluginStates[item.id] = state
    let current = pluginItems.first { $0.id == item.id } ?? item
    let retaining = state.status != .failure || current.plugin?.onError == .keepLast
    let text =
      retaining ? state.lastSuccess?.text ?? state.error ?? "…" : state.error ?? "Plugin failed"
    updateItemValue(text, for: item.id)
  }

  private func startPlugin(_ item: Item) {
    guard var configuration = item.plugin else { return }

    configuration.executable = ActionRunner.expand(configuration.executable)
    let sleep = pluginRestartSleep
    pluginTasks[item.id] = Task { [weak self, configuration] in
      var delay = 1.0

      repeat {
        guard !Task.isCancelled else { return }

        let generation = UUID()
        let input = PluginMailbox()
        input.send(PluginInput(event: "start", value: nil))
        self?.pluginHadOutput[item.id] = false
        self?.pluginGenerations[item.id] = generation
        self?.pluginInputs[item.id] = input
        var state = self?.pluginStates[item.id] ?? CommandState()
        state.status = .running
        state.error = nil
        self?.publishPlugin(state, item: item)
        let started = ContinuousClock.now

        do {
          try await PluginRunner.run(configuration: configuration, mailbox: input) {
            [weak self] value in
            await self?.receivePlugin(value, item: item, generation: generation)
          }
        } catch {
          guard !Task.isCancelled, self?.pluginGenerations[item.id] == generation else { return }

          var failed = self?.pluginStates[item.id] ?? CommandState()
          failed.status = .failure
          failed.error = error.localizedDescription
          self?.publishPlugin(failed, item: item)
        }

        guard !Task.isCancelled, self?.pluginGenerations[item.id] == generation else { return }

        let receivedOutput = self?.pluginHadOutput[item.id] == true
        self?.pluginGenerations[item.id] = nil
        self?.pluginInputs[item.id] = nil
        guard configuration.restart ?? true else { return }

        delay = Plugin.restartDelay(
          delay,
          uptime: started.duration(to: .now),
          receivedOutput: receivedOutput
        )

        do { try await sleep(.seconds(delay)) } catch { return }

        delay = min(30, delay * 2)
      } while !Task.isCancelled
    }
  }

  private func receivePlugin(_ value: PluginOutput, item: Item, generation: UUID) {
    guard pluginGenerations[item.id] == generation else { return }

    pluginHadOutput[item.id] = true
    publishPlugin(CommandState(status: .success, lastSuccess: value), item: item)
  }

  private func configureReminders(_ items: [Item]) {
    let old = reminderItems
    let ids = Set(items.map(\.id))
    for removed in old where !ids.contains(removed.id) { itemValues[removed.id] = nil }
    reminderItems = items
    guard !items.isEmpty else { return }

    let selected: Set<String>? =
      items.contains { $0.reminders?.listIds == nil }
      ? nil : Set(items.flatMap { $0.reminders?.listIds ?? [] })
    if old.isEmpty || reminders.listIds != selected {
      // Drop snapshots from the old selection before publishing a loading state.
      for item in items {
        widgetSnapshots[item.id] = nil
        itemSnapshots[item.id] = nil
      }
      reminders.start(listIds: selected) { [weak self] state in self?.updateReminders(state) }
    } else if case .reminders(let state) = widgetStates[.reminders] {
      updateReminders(state)
    }
  }

  private func configureCommands(_ items: [Item]) {
    let previous = Dictionary(uniqueKeysWithValues: commandItems.map { ($0.id, $0) })
    let ids = Set(items.map(\.id))

    for id in commandTasks.keys.filter({ !ids.contains($0) }) {
      commandTasks.removeValue(forKey: id)?.cancel()
    }

    commandItems = items
    commandStates = commandStates.filter { ids.contains($0.key) }
    let valueIDs = ids.union(pluginItems.map(\.id)).union(reminderItems.map(\.id))
    itemValues = itemValues.filter { valueIDs.contains($0.key) }

    for item in items
    where item.command?.sameExecution(as: previous[item.id]?.command) != true
      || previous[item.id]?.refresh != item.refresh
    {
      commandStates[item.id] = nil
      itemValues[item.id] = nil
      startCommand(item)
    }
  }

  private func publishCommand(_ state: CommandState, item: Item) {
    commandStates[item.id] = state
    let current = commandItems.first { $0.id == item.id } ?? item
    // Keep raw text so later cosmetic changes can adjust truncation and visibility.
    let retaining = state.status != .failure || current.command?.onError == .keepLast
    let text =
      retaining ? state.lastSuccess?.text ?? state.error ?? "…" : state.error ?? "Command failed"
    updateItemValue(text, for: item.id)
  }

  private func startCommand(_ item: Item, coalesce: Bool = false) {
    guard let command = item.command else { return }

    commandTasks[item.id]?.cancel()
    commandTasks[item.id] = Task { [weak self] in
      if coalesce {
        do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
      }
      repeat {
        guard !Task.isCancelled else { return }

        var state = self?.commandStates[item.id] ?? CommandState()
        state.status = .running
        state.error = nil
        self?.publishCommand(state, item: item)

        do {
          let result = try await ProcessRunner.run(
            executable: "/bin/sh",
            arguments: ["-c", command.script],
            timeout: command.timeout ?? 5,
            mergeStandardError: command.format != .json && command.output != .stdout
          )
          guard !Task.isCancelled else { return }

          if result.exitCode == 0 {
            state.lastSuccess = try CommandValue.decode(
              result.output,
              format: command.format ?? .text
            )
            state.status = .success
          } else {
            state.status = .failure
            state.error = "Exit \(result.exitCode): \(result.output)"
          }
        } catch {
          guard !Task.isCancelled else { return }

          state.status = .failure
          state.error = error is DecodingError ? "Invalid command JSON" : error.localizedDescription
        }

        guard !Task.isCancelled else { return }

        self?.publishCommand(state, item: item)
        let duration = item.refresh?.mode == .interval ? item.refresh?.seconds : nil
        guard let interval = duration else { return }

        do { try await Task.sleep(for: .seconds(interval)) } catch { return }
      } while !Task.isCancelled
    }
  }

  private func stopNative(_ types: Set<ItemType>) {
    if types.contains(.frontApplication) { application.stop() }
    if types.contains(.battery) { battery.stop() }
    if types.contains(.volume) { volume.stop() }
    if types.contains(.network) { network.stop() }
    if types.contains(.mail) { mail.stop() }
    if types.contains(.calendar) { calendar.stop() }
    if types.contains(.pomodoro) { pomodoro.stop() }
    if types.contains(.keepAwake) { keepAwake.stop() }
    if types.contains(.reminders) { reminders.stop() }
    if types.contains(.vpn) { vpn.stop() }
    if types.contains(.bluetooth) { bluetooth.stop() }
    if types.contains(.audioDevice) { audioDevice.stop() }
    if types.contains(.privacy) { privacy.stop() }
    if types.contains(.inputSource) { inputSource.stop() }
    if types.contains(.thermal) { thermal.stop() }
    if types.contains(.microphone) { microphone.stop() }
    if types.contains(.media) { media.stop() }
    if types.contains(.yabai) {
      yabai.stop()
      yabaiCaptures.removeAll()
    }
    if types.contains(.aerospace) {
      aerospace.stop()
      aerospaceCaptures.removeAll()
    }

    // A later activation must capture fresh data, not the stopped provider's last values.
    if !types.isDisjoint(with: widgetStates.keys) {
      widgetStates = widgetStates.filter { !types.contains($0.key) }
    }
    if !types.isDisjoint(with: sharedValues.keys) {
      sharedValues = sharedValues.filter { !types.contains($0.key) }
    }
    if types.contains(.frontApplication) { frontApplication = nil }
  }
}
