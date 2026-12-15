import Foundation

/// `DeskNotch --selftest`: the parsers that have to be right, checked on every build.
func selfTest() {
    func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }
    let sums: [(String, Double)] = [("2+3*4", 14), ("(2+3)*4", 20), ("2^3^2", 512), ("-3^2", -9), ("10/4", 2.5), ("1,250*2", 2500),
                                    ("50%", 0.5), ("200*15%", 30), ("sqrt(16)+1", 5), ("2×3÷4", 1.5), ("12*7=", 84), ("2^-1", 0.5), ("-(2+3)", -5), ("2 pi", .nan)]
    for (s, v) in sums {
        if v.isNaN { precondition(Calc.evaluate(s) == nil, "should reject \(s)") }
        else { precondition(near(Calc.evaluate(s), v), "\(s) = \(String(describing: Calc.evaluate(s))), want \(v)") }
    }
    precondition(Calc.evaluate("1/0") == nil && Calc.evaluate("(2+3") == nil && Calc.evaluate("") == nil)
    precondition(Calc.looksLikeMath("12*7") && Calc.looksLikeMath("sqrt(2)") && !Calc.looksLikeMath("42") && !Calc.looksLikeMath("what is 2+2"))

    precondition(Currency.parse("100 usd to pkr") == .init(amount: 100, from: "USD", to: "PKR"))
    precondition(Currency.parse("$20 in eur=") == .init(amount: 20, from: "USD", to: "EUR"))
    precondition(Currency.parse("1,500 GBP = jpy") == .init(amount: 1500, from: "GBP", to: "JPY"))
    precondition(Currency.parse("hello usd to pkr") == nil && Currency.parse("100 to pkr") == nil)

    let l = LyricsService.parse("[ar: x]\n[00:01.50]One\n[00:10.00][01:00.00]Chorus\n[00:05.25]\nplain")
    precondition(l.map(\.time) == [1.5, 5.25, 10, 60] && l.map(\.text) == ["One", "", "Chorus", "Chorus"], "\(l)")
    precondition(LyricsService.cleanTitle("Kesariya (From \"Brahmastra\") - Remix") == "Kesariya")
    precondition(LyricsService.splitArtists("Garvit - Priyansh, Jonita Gandhi & Aniket Shukla") == ["garvit", "priyansh", "jonita gandhi", "aniket shukla"])
    let est = LyricsService.parse(LyricsService.estimate("One\n\nTwo two", duration: 100))
    precondition(est.count == 2 && abs(est[0].time - 8) < 0.01 && est[1].time > est[0].time)
    precondition(DownloadsWatcher.finalName("movie.mp4.crdownload") == "movie.mp4" && DownloadsWatcher.finalName("a.zip.download") == "a.zip"
                 && DownloadsWatcher.finalName("Unconfirmed 123.crdownload") == nil && DownloadsWatcher.finalName("photo.png") == nil)
    precondition(clock(3725) == "1:02:05" && clock(65) == "1:05")
    let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
    let t1 = Todo.parse("Call Ali at 5pm", now: noon)
    precondition(t1.text == "Call Ali" && t1.due.map { Calendar.current.component(.hour, from: $0) == 17 && Calendar.current.isDate($0, inSameDayAs: noon) } == true, "\(t1)")
    let t2 = Todo.parse("Stretch in 20 min", now: noon)
    precondition(t2.text == "Stretch" && t2.due == noon.addingTimeInterval(1200), "\(t2)")
    let t3 = Todo.parse("Gym at 9am", now: noon)   // 9am already gone today: tomorrow
    precondition(t3.text == "Gym" && t3.due.map { !Calendar.current.isDate($0, inSameDayAs: noon) && Calendar.current.component(.hour, from: $0) == 9 } == true, "\(t3)")
    precondition(Todo.parse("Buy milk", now: noon).text == "Buy milk" && Todo.parse("Buy milk", now: noon).due == nil)
    let fullMoon = Date(timeIntervalSince1970: 948_418_920) // 21 Jan 2000, 04:42 UTC: a full moon
    precondition(Moon.phase(fullMoon).name == "Full" && Moon.phase(Date(timeIntervalSince1970: 947_182_440)).name == "New")
    let np = SystemNowPlaying.State.parse(Data(#"{"bundle":"com.google.Chrome","title":"Song","artist":"A","album":"","duration":200,"playing":1,"elapsed":10,"rate":1,"timestamp":1000,"artwork":""}"#.utf8))
    precondition(np?.0.bundle == "com.google.Chrome" && np?.0.playing == true && np?.artwork != nil && np?.artwork! == nil, "\(String(describing: np))")
    precondition(np.map { abs($0.0.position(at: Date(timeIntervalSince1970: 1005)) - 15) < 1e-6 } == true && np?.0.position(at: Date(timeIntervalSince1970: 9999)) == 200)
    precondition(SystemNowPlaying.State.parse(Data(#"{"title":"x","playing":0}"#.utf8))?.artwork == nil && SystemNowPlaying.State.parse(Data("junk".utf8)) == nil)
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 12))!
    let pt = PrayerService.parse(["Fajr": "05:34", "Sunrise": "07:03", "Dhuhr": "12:01 (PKT)", "Asr": "15:22", "Maghrib": "17:00", "Isha": "18:29"], on: day)
    precondition(pt.map(\.name) == PrayerService.names && Calendar.current.component(.hour, from: pt[3].date) == 15 && Calendar.current.component(.minute, from: pt[2].date) == 1)
    print("selftest ok")
}
