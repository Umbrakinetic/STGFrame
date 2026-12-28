## The menu shown when pausing, when running out of lives, and when clearing the game.
class_name PauseMenu
extends Control

enum Mode {
	PAUSE,
	GAME_OVER,
	GAME_CLEAR
}

const TITLES: Dictionary = {
	Mode.PAUSE: "PAUSED",
	Mode.GAME_OVER: "GAME OVER",
	Mode.GAME_CLEAR: "ALL CLEAR",
}

var mode: Mode = Mode.PAUSE

## The pause menu immediately closes after pressing "Escape" without this.
## This feels a little obtuse, but whatever
var switched_pause_this_frame: bool = false

var last_button: Button

## Pauses the game and shows the menu.
func open(new_mode: Mode):
	mode = new_mode
	%MainText.text = TITLES[mode]
	%ResumeButton.text = "Continue" if mode == Mode.GAME_OVER else "Resume"
	%ResumeButton.visible = mode != Mode.GAME_CLEAR
	%RestartButton.text = "Replay from Beginning" if mode == Mode.GAME_CLEAR else "Restart from Beginning"
	
	## Pressing up on the top button goes to the bottom one, and vice versa.
	var top_button: Button = %ResumeButton if %ResumeButton.visible else %RestartButton
	%RestartButton.focus_neighbor_top = %RestartButton.get_path_to(%DesktopButton if top_button == %RestartButton else %ResumeButton)
	%DesktopButton.focus_neighbor_bottom = %DesktopButton.get_path_to(top_button)
	
	%ConfirmationMenu.hide()
	%MainPauseMenu.show()
	
	switched_pause_this_frame = true
	get_tree().paused = true
	show()
	focus_first()
	
	await get_tree().process_frame
	switched_pause_this_frame = false
	
	## Prevents the player from scrolling the buttons by holding down a movement key prior to opening.
	for i in InputMap.get_actions():
		Input.action_release(i)

## Selects the button that the current mode starts on.
func focus_first():
	if mode == Mode.GAME_CLEAR: %MainMenuButton.grab_focus()
	else: %ResumeButton.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	## Only a normal pause can be closed with "Escape"
	if Input.is_action_just_pressed("pause") and mode == Mode.PAUSE and not switched_pause_this_frame:
		switched_pause_this_frame = true
		resume()
		
		await get_tree().process_frame
		switched_pause_this_frame = false
	
	if get_viewport().gui_get_focus_owner() is Button:
		last_button = get_viewport().gui_get_focus_owner()
	
	if Input.is_anything_pressed() and not get_viewport().gui_get_focus_owner() is Button:
		if last_button != null and last_button.is_visible_in_tree(): last_button.grab_focus()
		elif %ConfirmationMenu.visible: %ConfirmButton.grab_focus()
		else: focus_first()

func _on_resume_button_pressed() -> void:
	if mode == Mode.GAME_OVER:
		Gametray.continued_run = true
		Stage.player.lives = 2
	resume()

func resume():
	RenderingServer.global_shader_parameter_set("paused", false)
	hide()
	release_focus()
	get_tree().paused = false

func _on_restart_button_pressed() -> void:
	if mode == Mode.PAUSE: go_to_confirm("Restart from beginning stage", restart)
	else: restart()

func restart():
	Gametray.clear()
	if Gametray.full_run:
		var stage_1 = Gametray.stage_order[0]
		Transition.load_next_scene(Transition.STAGE, stage_1)
		await Transition.finished
		resume()
	else:
		var current_stage = load(get_tree().current_scene.get_script().get_path())
		Transition.load_next_scene(Transition.STAGE, current_stage)
		await Transition.finished
		resume()

func _on_main_menu_button_pressed() -> void:
	if mode == Mode.PAUSE: go_to_confirm("Return to Main Menu", go_to_main_menu)
	else: go_to_main_menu()

func go_to_main_menu():
	Gametray.clear()
	Transition.load_next_scene(Transition.MAIN_MENU)
	await Transition.finished
	resume()

func _on_desktop_button_pressed() -> void:
	go_to_confirm("Quit to Desktop", quit_to_desktop)

func quit_to_desktop():
	get_tree().quit()

var to_call: Callable

func go_to_confirm(request: String, action: Callable):
	%ConfirmationText.text = \
	"YOU ARE ABOUT TO: \n[color=yellow]" + request + "\n[/color]ARE YOU SURE?"
	
	to_call = action
	
	%MainPauseMenu.hide()
	%ConfirmationMenu.show()
	
	%ConfirmButton.grab_focus()

func _on_confirm_button_pressed() -> void:
	to_call.call()

func _on_back_button_pressed() -> void:
	%MainPauseMenu.show()
	%ConfirmationMenu.hide()
	
	focus_first()
