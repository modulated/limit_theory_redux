use gilrs::ev::filter::axis_dpad_to_button;
use gilrs::{EventType, Filter, GamepadId, Gilrs, GilrsBuilder};
use indexmap::IndexMap;

use super::*;
use crate::input::*;

pub struct GamepadDeviceState {
    name: String,

    control_state: ControlState,
    button_state: ButtonState<{ GamepadButton::SIZE }>,
    axis_state: AxisState<{ GamepadAxis::SIZE }>,
    button_analog_state: AxisState<{ GamepadButton::SIZE }>,
}

impl GamepadDeviceState {
    pub fn new(name: &str) -> Self {
        Self {
            name: name.into(),
            control_state: Default::default(),
            button_state: Default::default(),
            axis_state: Default::default(),
            button_analog_state: Default::default(),
        }
    }

    pub fn control_state(&self) -> &ControlState {
        &self.control_state
    }

    pub fn control_state_mut(&mut self) -> &mut ControlState {
        &mut self.control_state
    }

    pub fn reset(&mut self) {
        self.button_state.reset();
        self.axis_state.reset();
        self.button_analog_state.reset();
    }
}

pub struct GamepadState {
    gilrs: Option<Gilrs>,
    device_state: IndexMap<GamepadId, GamepadDeviceState>,
}

impl Default for GamepadState {
    fn default() -> Self {
        let gilrs = match GilrsBuilder::new()
            .add_included_mappings(true) // Load the latest mappings from GitHub
            .build()
        {
            Ok(gilrs) => Some(gilrs),
            Err(err) => {
                tracing::warn!("Gamepad support disabled (cannot initialize Gilrs): {err}");
                None
            }
        };

        Self {
            gilrs,
            device_state: Default::default(),
        }
    }
}

/// The value furthest from 0 (0 for none).
fn furthest(values: impl Iterator<Item = f32>) -> f32 {
    values.fold(0.0, |best, v| if v.abs() > best.abs() { v } else { best })
}

impl GamepadState {
    fn connected(&self) -> impl Iterator<Item = &GamepadDeviceState> {
        self.device_state
            .values()
            .filter(|state| state.control_state.is_connected())
    }

    /// Of all connected gamepads' values, the one furthest from rest: any of
    /// them can be used, and one that lies still (or a device that only calls
    /// itself a gamepad) does not hide the others.
    fn strongest(&self, value: impl Fn(&GamepadDeviceState) -> f32) -> f32 {
        furthest(self.connected().map(value))
    }

    pub fn reset(&mut self) {
        self.device_state
            .iter_mut()
            .for_each(|(_, state)| state.reset());
    }

    pub fn update(&mut self) -> Option<GamepadId> {
        let gilrs = self.gilrs.as_mut()?;
        let mut res = None;

        while let Some(gilrs_event) = gilrs.next_event().filter_ev(&axis_dpad_to_button, gilrs) {
            gilrs.update(&gilrs_event);

            let gamepad_id = gilrs_event.id;

            match gilrs_event.event {
                EventType::Connected => {
                    if let Some(state) = self.device_state.get_mut(&gamepad_id) {
                        state.reset();
                        state.control_state_mut().connect();
                    } else {
                        let pad = gilrs.gamepad(gilrs_event.id);
                        let device_state = GamepadDeviceState::new(pad.name());

                        self.device_state.insert(gamepad_id, device_state);
                    }
                }
                EventType::Disconnected => {
                    if let Some(state) = self.device_state.get_mut(&gamepad_id) {
                        state.control_state_mut().disconnect();
                    } else {
                        // TODO: warning?
                    }
                }
                EventType::ButtonChanged(gilrs_button, raw_value, _) => {
                    if let Some(button) = convert_button(gilrs_button)
                        && let Some(state) = self.device_state.get_mut(&gamepad_id)
                    {
                        state.button_state.update(button as _, raw_value != 0.0);
                        state.button_analog_state.update(button as _, raw_value);

                        if state.control_state.update() {
                            res = Some(gamepad_id);
                        }
                    }
                }
                EventType::AxisChanged(gilrs_axis, raw_value, _) => {
                    if let Some(axis) = convert_axis(gilrs_axis)
                        && let Some(state) = self.device_state.get_mut(&gamepad_id)
                    {
                        state.axis_state.update(axis as _, raw_value);

                        if state.control_state.update() {
                            res = Some(gamepad_id);
                        }
                    }
                }
                _ => (),
            };
        }

        gilrs.inc();

        res
    }
}

#[luajit_ffi_gen::luajit_ffi]
impl GamepadState {
    pub fn gamepads_count(&self) -> usize {
        self.device_state.len()
    }

    pub fn gamepad_id(&self, index: usize) -> Option<GamepadId> {
        self.device_state.get_index(index).map(|(id, _)| *id)
    }

    pub fn gamepad_name(&self, gamepad_id: GamepadId) -> Option<String> {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.name.clone())
    }

    pub fn value(&self, axis: GamepadAxis) -> f32 {
        self.strongest(|state| state.axis_state.value(axis as _))
    }

    pub fn delta(&self, axis: GamepadAxis) -> f32 {
        self.strongest(|state| state.axis_state.delta(axis as _))
    }

    /// Get the analog value of a button (useful for triggers that report pressure 0.0 to 1.0)
    pub fn value_analog(&self, button: GamepadButton) -> f32 {
        self.strongest(|state| state.button_analog_state.value(button as _))
    }

    /// Get the delta (change since last frame) of a button's analog value
    pub fn delta_analog(&self, button: GamepadButton) -> f32 {
        self.strongest(|state| state.button_analog_state.delta(button as _))
    }

    pub fn is_pressed(&self, button: GamepadButton) -> bool {
        self.connected()
            .any(|state| state.button_state.is_pressed(button as _))
    }

    pub fn is_down(&self, button: GamepadButton) -> bool {
        self.connected()
            .any(|state| state.button_state.is_down(button as _))
    }

    pub fn is_released(&self, button: GamepadButton) -> bool {
        self.connected()
            .any(|state| state.button_state.is_released(button as _))
    }

    pub fn value_by_id(&self, gamepad_id: GamepadId, axis: GamepadAxis) -> f32 {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.axis_state.value(axis as _))
            .unwrap_or_default() // TODO: return an error?
    }

    pub fn delta_by_id(&self, gamepad_id: GamepadId, axis: GamepadAxis) -> f32 {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.axis_state.delta(axis as _))
            .unwrap_or_default() // TODO: return an error?
    }

    pub fn value_analog_by_id(&self, gamepad_id: GamepadId, button: GamepadButton) -> f32 {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.button_analog_state.value(button as _))
            .unwrap_or_default()
    }

    pub fn delta_analog_by_id(&self, gamepad_id: GamepadId, button: GamepadButton) -> f32 {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.button_analog_state.delta(button as _))
            .unwrap_or_default()
    }

    pub fn is_pressed_by_id(&self, gamepad_id: GamepadId, button: GamepadButton) -> bool {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.button_state.is_pressed(button as _))
            .unwrap_or_default() // TODO: return an error?
    }

    pub fn is_down_by_id(&self, gamepad_id: GamepadId, button: GamepadButton) -> bool {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.button_state.is_down(button as _))
            .unwrap_or_default() // TODO: return an error?
    }

    pub fn is_released_by_id(&self, gamepad_id: GamepadId, button: GamepadButton) -> bool {
        self.device_state
            .get(&gamepad_id)
            .map(|state| state.button_state.is_released(button as _))
            .unwrap_or_default() // TODO: return an error?
    }
}

#[cfg(test)]
mod tests {
    use super::furthest;

    #[test]
    fn a_gamepad_at_rest_does_not_hide_another() {
        assert_eq!(furthest([0.0, -0.8, 0.2].into_iter()), -0.8);
        assert_eq!(furthest([0.0, 0.0].into_iter()), 0.0);
        assert_eq!(furthest([].into_iter()), 0.0);
    }
}
