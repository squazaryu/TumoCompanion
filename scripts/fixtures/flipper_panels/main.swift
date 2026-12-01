import Foundation

var layout = FlipperPanelLayout.default
precondition(layout.pages == [.status, .energy, .storage] && layout.start == .status)
precondition(layout.add(.time))
precondition(layout.move(.time, to: 0))
precondition(layout.selectStart(.time))
precondition(layout.remove(.time) && layout.start == .status)
while layout.pages.count > 1 { precondition(layout.remove(layout.pages.last!)) }
let only = layout
precondition(!layout.remove(layout.pages[0]) && layout == only)
let response = Data("schema=1;gen=4294967295;pages=203x;start=0;cycle=15;mode=1;dirty=0".utf8)
let snapshot = try FlipperPanelWire.decode(response)
precondition(snapshot.generation == UInt32.max && snapshot.layout.pages == [.storage, .status, .time])
let request = try FlipperPanelWire.layout(session: "1234ABCD", generation: snapshot.generation, layout: snapshot.layout)
precondition(String(data: request, encoding: .utf8) == "1234ABCD:4294967295:203x:0")
let cycleRequest = try FlipperPanelWire.cycle(session: "1234ABCD", expected: 0, value: 15)
precondition(String(data: cycleRequest, encoding: .utf8) == "1234ABCD:0:15")
for bad in [
    "schema=2;gen=0;pages=012x;start=0;cycle=0;mode=1;dirty=0",
    "schema=1;gen=4294967296;pages=012x;start=0;cycle=0;mode=1;dirty=0",
    "schema=1;gen=0;pages=001x;start=0;cycle=0;mode=1;dirty=0",
    "schema=1;gen=0;pages=0x2x;start=0;cycle=0;mode=1;dirty=0",
    "schema=1;gen=0;pages=xxxx;start=0;cycle=0;mode=1;dirty=0",
    "schema=1;gen=0;pages=012x;start=3;cycle=0;mode=1;dirty=0",
    "schema=1;gen=0;pages=012x;start=0;cycle=61;mode=1;dirty=0",
    "schema=1;schema=1;gen=0;pages=012x;start=0;cycle=0;mode=1;dirty=0",
] {
    precondition((try? FlipperPanelWire.decode(Data(bad.utf8))) == nil)
}
for value in 0...255 {
    let valid = [0, 5, 10, 15, 30, 60].contains(value)
    precondition(((try? FlipperPanelWire.cycle(session: "1234ABCD", expected: 0, value: value)) != nil) == valid)
}
print("Flipper panel model and wire cases passed")
