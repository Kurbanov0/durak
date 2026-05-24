extends RefCounted
class_name DurakAIBridge

## TCP client for the Python Durak AI server.
##
## Usage:
##   var bridge := DurakAIBridge.new()
##   bridge.connect_to_server("127.0.0.1", 5555)
##   var view = bridge.new_game(0, 42)         # human in seat 0, seed 42
##   # render view.legal_actions etc...
##   var view2 = bridge.step({"type": "PLAY_CARD", "card_index": 9})
##
## All calls are synchronous (blocking). For a real game UI, call from a
## background thread or yield via a Timer to avoid stalling the main loop.

const READ_TIMEOUT_MS := 5000

var _stream: StreamPeerTCP

func connect_to_server(host: String = "127.0.0.1", port: int = 5555) -> Error:
    _stream = StreamPeerTCP.new()
    var err := _stream.connect_to_host(host, port)
    if err != OK:
        return err
    # Wait for the connection to actually establish.
    var t0 := Time.get_ticks_msec()
    while _stream.get_status() == StreamPeerTCP.STATUS_CONNECTING:
        if Time.get_ticks_msec() - t0 > READ_TIMEOUT_MS:
            return ERR_TIMEOUT
        OS.delay_msec(10)
        _stream.poll()
    if _stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
        return ERR_CANT_CONNECT
    return OK

func close() -> void:
    if _stream != null:
        _stream.disconnect_from_host()
        _stream = null

func is_connected_to_server() -> bool:
    return _stream != null and _stream.get_status() == StreamPeerTCP.STATUS_CONNECTED

func new_game(human_seat: int = 0, seed: int = -1, ai_deterministic: bool = true) -> Dictionary:
    var req := {"cmd": "new_game", "human_seat": human_seat, "ai_deterministic": ai_deterministic}
    if seed >= 0:
        req["seed"] = seed
    return _request(req)

func step(action: Dictionary) -> Dictionary:
    return _request({"cmd": "step", "action": action})

func view() -> Dictionary:
    return _request({"cmd": "view"})

# ----- internal -----

func _request(req: Dictionary) -> Dictionary:
    if not is_connected_to_server():
        return {"ok": false, "error": "not connected"}
    var line := JSON.stringify(req) + "\n"
    var bytes := line.to_utf8_buffer()
    var err := _stream.put_data(bytes)
    if err != OK:
        return {"ok": false, "error": "send failed: %s" % err}
    var resp_line := _read_line()
    if resp_line.is_empty():
        return {"ok": false, "error": "empty response"}
    var parsed = JSON.parse_string(resp_line)
    if typeof(parsed) != TYPE_DICTIONARY:
        return {"ok": false, "error": "bad json: %s" % resp_line}
    return parsed

func _read_line() -> String:
    var buf := PackedByteArray()
    var t0 := Time.get_ticks_msec()
    while true:
        _stream.poll()
        var available := _stream.get_available_bytes()
        if available > 0:
            var chunk := _stream.get_data(available)
            if chunk[0] != OK:
                return ""
            for b in chunk[1]:
                if b == 10:  # '\n'
                    return buf.get_string_from_utf8()
                buf.push_back(b)
        else:
            if Time.get_ticks_msec() - t0 > READ_TIMEOUT_MS:
                return ""
            OS.delay_msec(2)
    return ""
