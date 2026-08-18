cask "applewispr" do
  version "0.5.0"
  sha256 "0acc636a9cecf5ca91da772e5e7579b8cbce86a72995923a38193b10e1be84da"

  url "https://github.com/tornikegomareli/AppleWispr/releases/download/v#{version}/AppleWispr.dmg",
      verified: "github.com/tornikegomareli/AppleWispr/"
  name "AppleWispr"
  desc "Lightning-fast, local first voice dictation from the notch"
  homepage "https://github.com/tornikegomareli/AppleWispr"

  depends_on macos: :tahoe
  depends_on arch: :arm64

  app "AppleWispr.app"

  uninstall quit: "com.slandau.AppleWispr"

  zap trash: [
    "~/Library/Application Support/AppleWispr",
    "~/Library/Preferences/com.slandau.AppleWispr.plist",
    "~/Library/Saved Application State/com.slandau.AppleWispr.savedState",
  ]

  caveats do
    <<~EOS
      AppleWispr needs Microphone, Speech Recognition, Accessibility and Input
      Monitoring permissions. It asks for them on first launch — dictation
      reads keys globally and inserts text into other apps.
    EOS
  end
end
