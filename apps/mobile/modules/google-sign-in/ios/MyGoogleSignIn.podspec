Pod::Spec.new do |s|
  s.name           = 'MyGoogleSignIn'
  s.version        = '1.0.0'
  s.summary        = 'A sample project summary'
  s.description    = 'A sample project description'
  s.author         = ''
  s.homepage       = 'https://docs.expo.dev/modules/'
  s.platforms      = { :ios => '16.4' }
  s.source         = { git: '' }
  s.static_framework = true

  s.dependency 'ExpoModulesCore'
  # Via SPM (not CocoaPods) so AppCheckCore/GTMSessionFetcher resolve once alongside
  # RNFB's SPM Firebase SDK.
  spm_dependency(s,
                 url: 'https://github.com/google/GoogleSignIn-iOS.git',
                 requirement: { kind: 'upToNextMajorVersion', minimumVersion: '10.1.0' },
                 products: ['GoogleSignIn'])

  # Swift/Objective-C compatibility
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
  }

  s.source_files = "**/*.{h,m,mm,swift,hpp,cpp}"
end
