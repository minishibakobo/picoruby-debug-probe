# picoruby-debug-probe

PicoRuby の mrbgem です。ゲージ（名前と値）とイベントの hook を持ち、ボタンなどの入力をきっかけに、ヒープや稼働時間などのデバッグ情報を集めて hook に渡します。出力先は持ちません。

## 使い方

```ruby
require 'debug_probe'

probe = DebugProbe.new
probe.gauge("LOOPS") { loops }
probe.watch(:key1) { key1.pressed? }
probe.on(:key1) { |snap| puts snap.to_lines }
probe.on(:error) { |e| puts e.message }

while true
  probe.poll
  sleep_ms 10
end
```

| メソッド | 内容 |
|---|---|
| `gauge(name) { value }` | スナップショットに載る項目を足します。 |
| `watch(event, debounce: 2) { bool }` | `poll` のたびに block を評価し、`debounce` 回続けて変わったときに、偽から真への変化で `event` を発火します。 |
| `on(event) { \|payload\| }` | `event` の hook を足します。 |
| `fire(event)` | スナップショットを作り、`event` の hook を呼び、スナップショットを返します。 |
| `poll` | `watch` を評価します。 |
| `sample` | ヒープの空きの最小値を記録します。 |
| `snapshot` | `Snapshot` を返します。`#to_lines` は `"NAME value"` の配列です。 |

標準のゲージは `LOOPS`、`UP MS`、`HEAP USED`、`HEAP FREE`、`HEAP MAXBLK`、`HEAP FRAG`、`HEAP MIN`、`STACK` です。`DebugProbe.new(builtin: false)` で外せます。発火したイベントごとに `<EVENT> FIRED` の回数が載ります。

hook が例外を出しても、同じイベントの残りの hook は呼ばれます。例外は `:error` の hook に渡され、`:error` の hook がなければ最初の例外を再送出します。

## ビルドに加える

```ruby
conf.gem gemdir: "/path/to/picoruby-debug-probe"
```

`picoruby-machine` と `picoruby-picorubyvm` に依存します。ヒープの値は、`PICORB_ALLOC_ESTALLOC` で作った VM だけが返します。ほかの VM では `nil` です。

## テスト

このrepoは[`pico`](https://github.com/minishibakobo/picoruby-selfhost)のprojectです。版は`pico.yml`と`pico.lock`にあります。

```console
picorake test   # または rake test
```

`test/`は、入れたPicoRubyのVMで走ります。ヒープと`Machine`の値は偽物を渡して確かめます。`PICORB_ALLOC_ESTALLOC`で作ったVMの実際の値は未確認です。

## ライセンス

MIT。`LICENSE` を参照してください。
