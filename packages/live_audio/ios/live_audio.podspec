Pod::Spec.new do |s|
  s.name             = 'live_audio'
  s.version          = '0.0.1'
  s.summary          = 'Microphone capture and speech playback in one AVAudioEngine (iOS).'
  s.description      = 'Voice processing (echo cancellation) uses the engine\'s own playback as the reference.'
  s.homepage         = 'https://example.com'
  s.license          = { :type => 'MIT' }
  s.author           = { 'futuremode2026' => 'dev@example.com' }
  s.source           = { :path => '.' }

  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'

  s.platform = :ios, '15.0'
  s.static_framework = true
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
