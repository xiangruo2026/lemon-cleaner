import Foundation

func expect(_ name: String, _ got: String, _ want: String) {
    if got != want {
        fputs("\(name): expected \(want), got \(got)\n", stderr)
        exit(1)
    }
}

expect("optional percent", Format.percent(Optional(18.4)), "18%")
expect("missing percent", Format.percent(nil as Double?), "—")
expect("memory fraction", Format.percent(0.53), "53%")
expect("zero fraction", Format.percent(0.0), "0%")
expect("full fraction", Format.percent(1.0), "100%")
expect("seventeen of thirty-two", Format.percent(17.0 / 32.0), "53%")
