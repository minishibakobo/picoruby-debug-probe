require "debug_probe"

class FakeVm
  def initialize(frees)
    @frees = frees
    @calls = 0
  end

  def memory_statistics
    free = @frees[@calls] || @frees[-1]
    @calls += 1
    {total: 1000, used: 1000 - free, free: free, max_free: free - 10, frag: 2}
  end
end

class FakeMachine
  def board_millis
    4242
  end

  def stack_usage
    77
  end
end

class DebugProbeTest < Picotest::Test
  def probe(frees = [500])
    DebugProbe.new(vm: FakeVm.new(frees), machine: FakeMachine.new)
  end

  def test_snapshot_has_the_builtin_gauges
    snap = probe.snapshot
    assert_equal 4242, snap["UP MS"]
    assert_equal 500, snap["HEAP FREE"]
    assert_equal 490, snap["HEAP MAXBLK"]
    assert_equal 77, snap["STACK"]
  end

  def test_builtin_can_be_turned_off
    snap = DebugProbe.new(builtin: false).snapshot
    assert_equal [], snap.pairs
  end

  def test_custom_gauge_is_read_at_each_snapshot
    n = 0
    p = DebugProbe.new(builtin: false)
    p.gauge("N") { n += 1 }
    p.snapshot
    assert_equal 2, p.snapshot["N"]
  end

  def test_heap_min_keeps_the_lowest_free
    p = probe([500, 300, 400])
    p.snapshot
    p.snapshot
    assert_equal 300, p.snapshot["HEAP MIN"]
  end

  def test_fire_calls_the_hooks_with_the_snapshot
    got = nil
    p = probe
    p.on(:key) { |snap| got = snap["HEAP FREE"] }
    p.fire(:key)
    assert_equal 500, got
  end

  def test_fire_counts_per_event
    p = probe
    p.fire(:key1)
    p.fire(:key1)
    p.fire(:key2)
    snap = p.snapshot
    assert_equal 2, snap["KEY1 FIRED"]
    assert_equal 1, snap["KEY2 FIRED"]
  end

  def test_fire_without_hooks_returns_the_snapshot
    assert_equal 500, probe.fire(:nobody)["HEAP FREE"]
  end

  def test_poll_fires_once_per_rising_edge
    down = false
    count = 0
    p = probe
    p.watch(:key, debounce: 1) { down }
    p.on(:key) { |_| count += 1 }
    p.poll
    down = true
    p.poll
    p.poll
    down = false
    p.poll
    down = true
    p.poll
    assert_equal 2, count
  end

  def test_poll_counts_loops
    p = probe
    p.poll
    p.poll
    p.poll
    assert_equal 3, p.loops
    assert_equal 3, p.snapshot["LOOPS"]
  end

  def test_a_failing_hook_does_not_stop_the_others
    ran = false
    seen = nil
    p = probe
    p.on(:key) { |_| raise "boom" }
    p.on(:key) { |_| ran = true }
    p.on(:error) { |e| seen = e.message }
    p.fire(:key)
    assert ran
    assert_equal "boom", seen
  end

  def test_a_failing_hook_without_error_handler_is_raised
    p = probe
    p.on(:key) { |_| raise "boom" }
    raised = nil
    begin
      p.fire(:key)
    rescue => e
      raised = e.message
    end
    assert_equal "boom", raised
  end

  def test_debounce_needs_consecutive_polls
    down = false
    count = 0
    p = probe
    p.watch(:key) { down }
    p.on(:key) { |_| count += 1 }
    down = true
    p.poll
    down = false
    p.poll
    down = true
    p.poll
    assert_equal 0, count
    p.poll
    assert_equal 1, count
  end

  def test_a_raising_hook_does_not_refire_while_the_key_is_held
    count = 0
    p = probe
    p.watch(:key, debounce: 1) { true }
    p.on(:key) { |_| count += 1; raise "boom" }
    p.on(:error) { |_| }
    p.poll
    p.poll
    p.poll
    assert_equal 1, count
  end

  def test_every_failing_hook_is_reported
    seen = []
    p = probe
    p.on(:key) { |_| raise "one" }
    p.on(:key) { |_| raise "two" }
    p.on(:error) { |e| seen << e.message }
    p.fire(:key)
    assert_equal ["one", "two"], seen
  end

  def test_sample_updates_the_low_water_mark
    p = probe([500, 200, 400])
    p.snapshot
    p.sample
    assert_equal 200, p.snapshot["HEAP MIN"]
  end

  def test_to_lines_prints_one_item_per_line_with_a_dash_for_nil
    p = DebugProbe.new(builtin: false)
    p.gauge("A") { 1 }
    p.gauge("B") { nil }
    assert_equal ["A 1", "B -"], p.snapshot.to_lines
  end
end
