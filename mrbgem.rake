MRuby::Gem::Specification.new('picoruby-debug-probe') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'Gauges and event hooks for debugging PicoRuby programs'
  spec.require_name = 'debug_probe'
  spec.add_dependency 'picoruby-machine'
  spec.add_dependency 'picoruby-picorubyvm'
end
