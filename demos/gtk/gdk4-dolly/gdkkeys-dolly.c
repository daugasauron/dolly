/* Keys: a browser names the key's place (code) and what it writes (key). The
 * keymap starts as the US layout and learns each key's two levels from the
 * records, so that a key binding finds the key that writes its letter.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"
#include "gdkkeysyms.h"

#include <string.h>

typedef GdkKeymap GdkDollyKeymap;
typedef GdkKeymapClass GdkDollyKeymapClass;
GType gdk_dolly_keymap_get_type (void);
G_DEFINE_TYPE (GdkDollyKeymap, gdk_dolly_keymap, GDK_TYPE_KEYMAP)

/* X's number for each code (its evdev number and 8) and the US layout's two levels. */
static const struct { const char *code; guint16 keycode; guint base, shifted; } us_keys[] = {
  { "Escape", 9, GDK_KEY_Escape, GDK_KEY_Escape },
  { "Digit1", 10, GDK_KEY_1, GDK_KEY_exclam },
  { "Digit2", 11, GDK_KEY_2, GDK_KEY_at },
  { "Digit3", 12, GDK_KEY_3, GDK_KEY_numbersign },
  { "Digit4", 13, GDK_KEY_4, GDK_KEY_dollar },
  { "Digit5", 14, GDK_KEY_5, GDK_KEY_percent },
  { "Digit6", 15, GDK_KEY_6, GDK_KEY_asciicircum },
  { "Digit7", 16, GDK_KEY_7, GDK_KEY_ampersand },
  { "Digit8", 17, GDK_KEY_8, GDK_KEY_asterisk },
  { "Digit9", 18, GDK_KEY_9, GDK_KEY_parenleft },
  { "Digit0", 19, GDK_KEY_0, GDK_KEY_parenright },
  { "Minus", 20, GDK_KEY_minus, GDK_KEY_underscore },
  { "Equal", 21, GDK_KEY_equal, GDK_KEY_plus },
  { "Backspace", 22, GDK_KEY_BackSpace, GDK_KEY_BackSpace },
  { "Tab", 23, GDK_KEY_Tab, GDK_KEY_ISO_Left_Tab },
  { "KeyQ", 24, GDK_KEY_q, GDK_KEY_Q },
  { "KeyW", 25, GDK_KEY_w, GDK_KEY_W },
  { "KeyE", 26, GDK_KEY_e, GDK_KEY_E },
  { "KeyR", 27, GDK_KEY_r, GDK_KEY_R },
  { "KeyT", 28, GDK_KEY_t, GDK_KEY_T },
  { "KeyY", 29, GDK_KEY_y, GDK_KEY_Y },
  { "KeyU", 30, GDK_KEY_u, GDK_KEY_U },
  { "KeyI", 31, GDK_KEY_i, GDK_KEY_I },
  { "KeyO", 32, GDK_KEY_o, GDK_KEY_O },
  { "KeyP", 33, GDK_KEY_p, GDK_KEY_P },
  { "BracketLeft", 34, GDK_KEY_bracketleft, GDK_KEY_braceleft },
  { "BracketRight", 35, GDK_KEY_bracketright, GDK_KEY_braceright },
  { "Enter", 36, GDK_KEY_Return, GDK_KEY_Return },
  { "ControlLeft", 37, GDK_KEY_Control_L, GDK_KEY_Control_L },
  { "KeyA", 38, GDK_KEY_a, GDK_KEY_A },
  { "KeyS", 39, GDK_KEY_s, GDK_KEY_S },
  { "KeyD", 40, GDK_KEY_d, GDK_KEY_D },
  { "KeyF", 41, GDK_KEY_f, GDK_KEY_F },
  { "KeyG", 42, GDK_KEY_g, GDK_KEY_G },
  { "KeyH", 43, GDK_KEY_h, GDK_KEY_H },
  { "KeyJ", 44, GDK_KEY_j, GDK_KEY_J },
  { "KeyK", 45, GDK_KEY_k, GDK_KEY_K },
  { "KeyL", 46, GDK_KEY_l, GDK_KEY_L },
  { "Semicolon", 47, GDK_KEY_semicolon, GDK_KEY_colon },
  { "Quote", 48, GDK_KEY_apostrophe, GDK_KEY_quotedbl },
  { "Backquote", 49, GDK_KEY_grave, GDK_KEY_asciitilde },
  { "ShiftLeft", 50, GDK_KEY_Shift_L, GDK_KEY_Shift_L },
  { "Backslash", 51, GDK_KEY_backslash, GDK_KEY_bar },
  { "KeyZ", 52, GDK_KEY_z, GDK_KEY_Z },
  { "KeyX", 53, GDK_KEY_x, GDK_KEY_X },
  { "KeyC", 54, GDK_KEY_c, GDK_KEY_C },
  { "KeyV", 55, GDK_KEY_v, GDK_KEY_V },
  { "KeyB", 56, GDK_KEY_b, GDK_KEY_B },
  { "KeyN", 57, GDK_KEY_n, GDK_KEY_N },
  { "KeyM", 58, GDK_KEY_m, GDK_KEY_M },
  { "Comma", 59, GDK_KEY_comma, GDK_KEY_less },
  { "Period", 60, GDK_KEY_period, GDK_KEY_greater },
  { "Slash", 61, GDK_KEY_slash, GDK_KEY_question },
  { "ShiftRight", 62, GDK_KEY_Shift_R, GDK_KEY_Shift_R },
  { "NumpadMultiply", 63, GDK_KEY_KP_Multiply, GDK_KEY_KP_Multiply },
  { "AltLeft", 64, GDK_KEY_Alt_L, GDK_KEY_Alt_L },
  { "Space", 65, GDK_KEY_space, GDK_KEY_space },
  { "CapsLock", 66, GDK_KEY_Caps_Lock, GDK_KEY_Caps_Lock },
  { "F1", 67, GDK_KEY_F1, GDK_KEY_F1 },
  { "F2", 68, GDK_KEY_F2, GDK_KEY_F2 },
  { "F3", 69, GDK_KEY_F3, GDK_KEY_F3 },
  { "F4", 70, GDK_KEY_F4, GDK_KEY_F4 },
  { "F5", 71, GDK_KEY_F5, GDK_KEY_F5 },
  { "F6", 72, GDK_KEY_F6, GDK_KEY_F6 },
  { "F7", 73, GDK_KEY_F7, GDK_KEY_F7 },
  { "F8", 74, GDK_KEY_F8, GDK_KEY_F8 },
  { "F9", 75, GDK_KEY_F9, GDK_KEY_F9 },
  { "F10", 76, GDK_KEY_F10, GDK_KEY_F10 },
  { "NumLock", 77, GDK_KEY_Num_Lock, GDK_KEY_Num_Lock },
  { "ScrollLock", 78, GDK_KEY_Scroll_Lock, GDK_KEY_Scroll_Lock },
  { "Numpad7", 79, GDK_KEY_KP_Home, GDK_KEY_KP_7 },
  { "Numpad8", 80, GDK_KEY_KP_Up, GDK_KEY_KP_8 },
  { "Numpad9", 81, GDK_KEY_KP_Page_Up, GDK_KEY_KP_9 },
  { "NumpadSubtract", 82, GDK_KEY_KP_Subtract, GDK_KEY_KP_Subtract },
  { "Numpad4", 83, GDK_KEY_KP_Left, GDK_KEY_KP_4 },
  { "Numpad5", 84, GDK_KEY_KP_Begin, GDK_KEY_KP_5 },
  { "Numpad6", 85, GDK_KEY_KP_Right, GDK_KEY_KP_6 },
  { "NumpadAdd", 86, GDK_KEY_KP_Add, GDK_KEY_KP_Add },
  { "Numpad1", 87, GDK_KEY_KP_End, GDK_KEY_KP_1 },
  { "Numpad2", 88, GDK_KEY_KP_Down, GDK_KEY_KP_2 },
  { "Numpad3", 89, GDK_KEY_KP_Page_Down, GDK_KEY_KP_3 },
  { "Numpad0", 90, GDK_KEY_KP_Insert, GDK_KEY_KP_0 },
  { "NumpadDecimal", 91, GDK_KEY_KP_Delete, GDK_KEY_KP_Decimal },
  { "IntlBackslash", 94, GDK_KEY_less, GDK_KEY_greater },
  { "F11", 95, GDK_KEY_F11, GDK_KEY_F11 },
  { "F12", 96, GDK_KEY_F12, GDK_KEY_F12 },
  { "NumpadEnter", 104, GDK_KEY_KP_Enter, GDK_KEY_KP_Enter },
  { "ControlRight", 105, GDK_KEY_Control_R, GDK_KEY_Control_R },
  { "NumpadDivide", 106, GDK_KEY_KP_Divide, GDK_KEY_KP_Divide },
  { "PrintScreen", 107, GDK_KEY_Print, GDK_KEY_Print },
  { "AltRight", 108, GDK_KEY_Alt_R, GDK_KEY_Alt_R },
  { "Home", 110, GDK_KEY_Home, GDK_KEY_Home },
  { "ArrowUp", 111, GDK_KEY_Up, GDK_KEY_Up },
  { "PageUp", 112, GDK_KEY_Page_Up, GDK_KEY_Page_Up },
  { "ArrowLeft", 113, GDK_KEY_Left, GDK_KEY_Left },
  { "ArrowRight", 114, GDK_KEY_Right, GDK_KEY_Right },
  { "End", 115, GDK_KEY_End, GDK_KEY_End },
  { "ArrowDown", 116, GDK_KEY_Down, GDK_KEY_Down },
  { "PageDown", 117, GDK_KEY_Page_Down, GDK_KEY_Page_Down },
  { "Insert", 118, GDK_KEY_Insert, GDK_KEY_Insert },
  { "Delete", 119, GDK_KEY_Delete, GDK_KEY_Delete },
  { "Pause", 127, GDK_KEY_Pause, GDK_KEY_Pause },
  { "MetaLeft", 133, GDK_KEY_Super_L, GDK_KEY_Super_L },
  { "MetaRight", 134, GDK_KEY_Super_R, GDK_KEY_Super_R },
  { "ContextMenu", 135, GDK_KEY_Menu, GDK_KEY_Menu },
};

/* The keys a browser names by a word. */
static const struct { const char *key; guint keyval, right; } named_keys[] = {
  { "Enter", GDK_KEY_Return, 0 }, { "Tab", GDK_KEY_Tab, 0 }, { "Backspace", GDK_KEY_BackSpace, 0 },
  { "Escape", GDK_KEY_Escape, 0 }, { "Delete", GDK_KEY_Delete, 0 }, { "Insert", GDK_KEY_Insert, 0 },
  { "Home", GDK_KEY_Home, 0 }, { "End", GDK_KEY_End, 0 }, { "PageUp", GDK_KEY_Page_Up, 0 },
  { "PageDown", GDK_KEY_Page_Down, 0 }, { "ArrowLeft", GDK_KEY_Left, 0 }, { "ArrowRight", GDK_KEY_Right, 0 },
  { "ArrowUp", GDK_KEY_Up, 0 }, { "ArrowDown", GDK_KEY_Down, 0 }, { "Clear", GDK_KEY_Clear, 0 },
  { "Shift", GDK_KEY_Shift_L, GDK_KEY_Shift_R }, { "Control", GDK_KEY_Control_L, GDK_KEY_Control_R },
  { "Alt", GDK_KEY_Alt_L, GDK_KEY_Alt_R }, { "Meta", GDK_KEY_Super_L, GDK_KEY_Super_R },
  { "OS", GDK_KEY_Super_L, GDK_KEY_Super_R }, { "AltGraph", GDK_KEY_ISO_Level3_Shift, 0 },
  { "CapsLock", GDK_KEY_Caps_Lock, 0 }, { "NumLock", GDK_KEY_Num_Lock, 0 }, { "ScrollLock", GDK_KEY_Scroll_Lock, 0 },
  { "Pause", GDK_KEY_Pause, 0 }, { "PrintScreen", GDK_KEY_Print, 0 }, { "ContextMenu", GDK_KEY_Menu, 0 },
  { "F1", GDK_KEY_F1, 0 }, { "F2", GDK_KEY_F2, 0 }, { "F3", GDK_KEY_F3, 0 }, { "F4", GDK_KEY_F4, 0 },
  { "F5", GDK_KEY_F5, 0 }, { "F6", GDK_KEY_F6, 0 }, { "F7", GDK_KEY_F7, 0 }, { "F8", GDK_KEY_F8, 0 },
  { "F9", GDK_KEY_F9, 0 }, { "F10", GDK_KEY_F10, 0 }, { "F11", GDK_KEY_F11, 0 }, { "F12", GDK_KEY_F12, 0 },
};

/* The keypad's keys by what they write. */
static const struct { gunichar character; guint keyval; } keypad_keys[] = {
  { '.', GDK_KEY_KP_Decimal }, { ',', GDK_KEY_KP_Separator }, { '+', GDK_KEY_KP_Add }, { '-', GDK_KEY_KP_Subtract },
  { '*', GDK_KEY_KP_Multiply }, { '/', GDK_KEY_KP_Divide }, { '=', GDK_KEY_KP_Equal },
};

#define KEYCODES 256
static guint levels[KEYCODES][2];

static void
gdk_dolly_keymap_init (GdkDollyKeymap *keymap)
{
  gsize i;

  for (i = 0; i < G_N_ELEMENTS (us_keys); i++)
    {
      levels[us_keys[i].keycode][0] = us_keys[i].base;
      levels[us_keys[i].keycode][1] = us_keys[i].shifted;
    }
}

GdkModifierType
_gdk_dolly_modifiers (guint32 modifiers)
{
  return ((modifiers & DOLLY_INPUT_MOD_SHIFT) ? GDK_SHIFT_MASK : 0) |
         ((modifiers & DOLLY_INPUT_MOD_CONTROL) ? GDK_CONTROL_MASK : 0) |
         ((modifiers & DOLLY_INPUT_MOD_ALT) ? GDK_ALT_MASK : 0) |
         ((modifiers & DOLLY_INPUT_MOD_META) ? GDK_SUPER_MASK : 0) |
         ((modifiers & DOLLY_INPUT_MOD_CAPS_LOCK) ? GDK_LOCK_MASK : 0);
}

static gboolean
is_letter (guint keyval)
{
  return gdk_keyval_to_lower (keyval) != gdk_keyval_to_upper (keyval);
}

static guint
keyval_of (const char *key, const char *code, gboolean shift)
{
  const gboolean keypad = g_str_has_prefix (code, "Numpad");
  gunichar character = g_utf8_get_char_validated (key, -1);
  gsize i;

  if (character != (gunichar) -1 && character != (gunichar) -2 && character != 0 && *g_utf8_next_char (key) == 0)
    {
      if (keypad && character >= '0' && character <= '9')
        return GDK_KEY_KP_0 + (character - '0');
      for (i = 0; keypad && i < G_N_ELEMENTS (keypad_keys); i++)
        if (keypad_keys[i].character == character)
          return keypad_keys[i].keyval;
      return gdk_unicode_to_keyval (character);
    }
  if (keypad && strcmp (key, "Enter") == 0)
    return GDK_KEY_KP_Enter;
  if (shift && strcmp (key, "Tab") == 0)
    return GDK_KEY_ISO_Left_Tab;
  for (i = 0; i < G_N_ELEMENTS (named_keys); i++)
    if (strcmp (named_keys[i].key, key) == 0)
      return named_keys[i].right && g_str_has_suffix (code, "Right") ? named_keys[i].right : named_keys[i].keyval;
  return 0;
}

/* The key of a record: its keyval and X's keycode. FALSE for a record that
 * names no key (a dead key, a composition in progress). */
gboolean
_gdk_dolly_keymap_translate (const dolly_input_event *record, guint *keyval, guint *keycode, gboolean *is_modifier)
{
  char key[DOLLY_INPUT_EVENT_DATA_SIZE + 1], code[DOLLY_INPUT_EVENT_DATA_SIZE + 1];
  const gboolean shift = (record->modifiers & DOLLY_INPUT_MOD_SHIFT) != 0;
  guint value, number = 0;
  gsize i;

  if ((gsize) record->key_length + record->code_length > sizeof (record->data))
    return FALSE;
  memcpy (key, record->data, record->key_length);
  key[record->key_length] = 0;
  memcpy (code, record->data + record->key_length, record->code_length);
  code[record->code_length] = 0;
  for (i = 0; i < G_N_ELEMENTS (us_keys); i++)
    if (strcmp (us_keys[i].code, code) == 0)
      number = us_keys[i].keycode;
  value = keyval_of (key, code, shift);
  if (value == 0)
    return FALSE;

  /* What this key writes here, if the layout is not the one assumed: both of
   * a letter's levels at once. Alt and Meta may select a third level, which
   * the map does not hold. */
  if (number != 0 && !(record->modifiers & (DOLLY_INPUT_MOD_ALT | DOLLY_INPUT_MOD_META)))
    {
      guint base = levels[number][0], shifted = levels[number][1];
      if (is_letter (value))
        {
          base = gdk_keyval_to_lower (value);
          shifted = gdk_keyval_to_upper (value);
        }
      else if (!is_letter (levels[number][0]) || base == shifted)
        *(shift ? &shifted : &base) = value;
      else
        base = shifted = value;
      if (base != levels[number][0] || shifted != levels[number][1])
        {
          levels[number][0] = base;
          levels[number][1] = shifted;
          if (_gdk_dolly->keymap)
            g_signal_emit_by_name (_gdk_dolly->keymap, "keys-changed");
        }
    }
  *keyval = value;
  *keycode = number;
  *is_modifier = (value >= GDK_KEY_Shift_L && value <= GDK_KEY_Hyper_R) || value == GDK_KEY_ISO_Level3_Shift ||
                 value == GDK_KEY_Num_Lock;
  return TRUE;
}

/* What an event of the key holds: the key the record named, and that key as
 * the map has it without Caps Lock, for GTK's shortcuts. */
void
_gdk_dolly_keymap_translated (guint keycode, guint keyval, GdkModifierType state, GdkTranslatedKey *translated,
                              GdkTranslatedKey *no_lock)
{
  const gboolean known = keycode < KEYCODES && levels[keycode][0] != 0;
  const guint base = known ? levels[keycode][0] : keyval, shifted = known ? levels[keycode][1] : keyval;
  const int level = (state & GDK_SHIFT_MASK) ? 1 : 0;
  const GdkModifierType consumed = base == shifted ? 0 : GDK_SHIFT_MASK | (is_letter (base) ? GDK_LOCK_MASK : 0);

  *translated = (GdkTranslatedKey) { keyval, consumed, 0, level };
  *no_lock = *translated;
  if ((state & GDK_LOCK_MASK) && known && is_letter (base))
    *no_lock = (GdkTranslatedKey) { level ? shifted : base, consumed, 0, level };
}

GdkKeymap *
_gdk_dolly_display_get_keymap (GdkDisplay *display)
{
  GdkDollyDisplay *dolly = GDK_DOLLY_DISPLAY (display);

  if (dolly->keymap == NULL)
    dolly->keymap = g_object_new (gdk_dolly_keymap_get_type (), "display", display, NULL);
  return dolly->keymap;
}

static PangoDirection keymap_get_direction (GdkKeymap *keymap) { return PANGO_DIRECTION_NEUTRAL; }
static gboolean keymap_have_bidi_layouts (GdkKeymap *keymap) { return FALSE; }
static gboolean keymap_get_caps_lock_state (GdkKeymap *keymap) { return (_gdk_dolly->state & GDK_LOCK_MASK) != 0; }
static gboolean keymap_get_num_lock_state (GdkKeymap *keymap) { return FALSE; }
static gboolean keymap_get_scroll_lock_state (GdkKeymap *keymap) { return FALSE; }

static guint
keymap_get_modifier_state (GdkKeymap *keymap)
{
  return _gdk_dolly->state & (GDK_SHIFT_MASK | GDK_CONTROL_MASK | GDK_ALT_MASK | GDK_SUPER_MASK | GDK_LOCK_MASK);
}

static gboolean
keymap_get_entries_for_keyval (GdkKeymap *keymap, guint keyval, GArray *found)
{
  const guint before = found->len;
  guint number, level;

  for (number = 0; number < KEYCODES; number++)
    for (level = 0; level < 2; level++)
      if (levels[number][level] == keyval && (level == 0 || levels[number][0] != keyval))
        {
          const GdkKeymapKey entry = { number, 0, level };
          g_array_append_val (found, entry);
        }
  return found->len > before;
}

static gboolean
keymap_get_entries_for_keycode (GdkKeymap *keymap, guint keycode, GdkKeymapKey **keys, guint **keyvals, int *n_entries)
{
  const gboolean known = keycode < KEYCODES && levels[keycode][0] != 0;
  guint level;

  *n_entries = known ? 2 : 0;
  if (keys)
    *keys = known ? g_new0 (GdkKeymapKey, 2) : NULL;
  if (keyvals)
    *keyvals = known ? g_new0 (guint, 2) : NULL;
  for (level = 0; known && level < 2; level++)
    {
      if (keys)
        (*keys)[level] = (GdkKeymapKey) { keycode, 0, level };
      if (keyvals)
        (*keyvals)[level] = levels[keycode][level];
    }
  return known;
}

static guint
keymap_lookup_key (GdkKeymap *keymap, const GdkKeymapKey *key)
{
  return key->keycode < KEYCODES && key->group == 0 && key->level >= 0 && key->level < 2
      ? levels[key->keycode][key->level] : 0;
}

static gboolean
keymap_translate_keyboard_state (GdkKeymap *keymap, guint keycode, GdkModifierType state, int group,
                                 guint *keyval, int *effective_group, int *level, GdkModifierType *consumed)
{
  const gboolean known = keycode < KEYCODES && levels[keycode][0] != 0;
  const guint base = known ? levels[keycode][0] : 0, shifted = known ? levels[keycode][1] : 0;
  int which = (state & GDK_SHIFT_MASK) ? 1 : 0;

  if ((state & GDK_LOCK_MASK) && is_letter (base))
    which ^= 1;
  if (keyval)
    *keyval = which ? shifted : base;
  if (effective_group)
    *effective_group = 0;
  if (level)
    *level = which;
  if (consumed)
    *consumed = base == shifted ? 0 : GDK_SHIFT_MASK | (is_letter (base) ? GDK_LOCK_MASK : 0);
  return known;
}

static void
gdk_dolly_keymap_class_init (GdkDollyKeymapClass *class)
{
  class->get_direction = keymap_get_direction;
  class->have_bidi_layouts = keymap_have_bidi_layouts;
  class->get_caps_lock_state = keymap_get_caps_lock_state;
  class->get_num_lock_state = keymap_get_num_lock_state;
  class->get_scroll_lock_state = keymap_get_scroll_lock_state;
  class->get_entries_for_keyval = keymap_get_entries_for_keyval;
  class->get_entries_for_keycode = keymap_get_entries_for_keycode;
  class->lookup_key = keymap_lookup_key;
  class->translate_keyboard_state = keymap_translate_keyboard_state;
  class->get_modifier_state = keymap_get_modifier_state;
}
