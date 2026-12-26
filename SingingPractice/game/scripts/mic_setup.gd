class_name MicSetup
extends RefCounted

## Starts the muted MicInput bus and returns its capture effect.


static func start(mic_player: AudioStreamPlayer) -> AudioEffectCapture:
	var bus_index := AudioServer.get_bus_index("MicInput")
	if bus_index < 0:
		return null
	AudioServer.set_bus_mute(bus_index, true)
	var capture := AudioServer.get_bus_effect(bus_index, 0) as AudioEffectCapture
	if mic_player.stream == null:
		mic_player.stream = AudioStreamMicrophone.new()
	mic_player.bus = "MicInput"
	if not mic_player.playing:
		mic_player.play()
	return capture
