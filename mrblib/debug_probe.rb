class DebugProbe
  def initialize(builtin: true, vm: PicoRubyVM, machine: Machine)
    @gauges = []
    @hooks = {}
    @watches = []
    @fired = {}
    @loops = 0
    @min_free = nil
    @stats = nil
    @builtin = builtin
    @vm = vm
    @machine = machine
    add_builtin_gauges if builtin
  end

  def gauge(name, &block)
    @gauges << [name, block]
    self
  end

  def on(event, &block)
    list = @hooks[event]
    if list.nil?
      list = []
      @hooks[event] = list
    end
    list << block
    self
  end

  def watch(event, debounce: 2, &block)
    @watches << [event, block, false, 0, debounce]
    self
  end

  def poll
    @loops += 1
    watches = @watches
    i = 0
    while i < watches.size
      entry = watches[i]
      active = entry[1].call ? true : false
      if active == entry[2]
        entry[3] = 0
      else
        entry[3] += 1
        if entry[3] >= entry[4]
          entry[2] = active
          entry[3] = 0
          fire(entry[0]) if active
        end
      end
      i += 1
    end
    nil
  end

  def fire(event)
    @fired[event] = (@fired[event] || 0) + 1
    snap = snapshot
    run_hooks(event, snap)
    snap
  end

  def snapshot
    sample_heap if @builtin
    pairs = []
    gauges = @gauges
    i = 0
    while i < gauges.size
      pairs << [gauges[i][0], gauges[i][1].call]
      i += 1
    end
    fired = @fired
    keys = fired.keys
    j = 0
    while j < keys.size
      pairs << ["#{keys[j].to_s.upcase} FIRED", fired[keys[j]]]
      j += 1
    end
    Snapshot.new(pairs)
  end

  def loops
    @loops
  end

  def sample
    sample_heap if @builtin
    nil
  end

  private

  def run_hooks(event, payload)
    list = @hooks[event]
    return if list.nil?
    failures = []
    i = 0
    while i < list.size
      begin
        list[i].call(payload)
      rescue StandardError => e
        failures << e
      end
      i += 1
    end
    report_failures(event, failures)
  end

  def report_failures(event, failures)
    return if failures.empty?
    handlers = event == :error ? nil : @hooks[:error]
    raise failures[0] if handlers.nil? || handlers.empty?
    j = 0
    while j < failures.size
      k = 0
      while k < handlers.size
        handlers[k].call(failures[j])
        k += 1
      end
      j += 1
    end
  end

  def add_builtin_gauges
    gauge("LOOPS") { @loops }
    gauge("UP MS") { @machine.board_millis }
    gauge("HEAP USED") { heap(:used) }
    gauge("HEAP FREE") { heap(:free) }
    gauge("HEAP MAXBLK") { heap(:max_free) }
    gauge("HEAP FRAG") { heap(:frag) }
    gauge("HEAP MIN") { heap_min }
    gauge("STACK") { @machine.stack_usage }
  end

  def sample_heap
    @stats = @vm.memory_statistics
    free = @stats[:free]
    @min_free = free if free && (@min_free.nil? || free < @min_free)
  end

  def heap(key)
    @stats[key]
  end

  def heap_min
    @min_free
  end

  class Snapshot
    attr_reader :pairs

    def initialize(pairs)
      @pairs = pairs
    end

    def [](name)
      i = 0
      while i < @pairs.size
        return @pairs[i][1] if @pairs[i][0] == name
        i += 1
      end
      nil
    end

    def to_lines
      out = []
      i = 0
      while i < @pairs.size
        value = @pairs[i][1]
        out << "#{@pairs[i][0]} #{value.nil? ? "-" : value}"
        i += 1
      end
      out
    end
  end
end
