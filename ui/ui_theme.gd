class_name UiTheme
extends RefCounted
## Shared UI resources. The look itself lives in ui/theme.tres (open it in the editor to tweak);
## Labels and Buttons pick a style with theme_type_variation: "Title", "Heading", "Small",
## "Message", "BigButton".

const THEME := preload("res://ui/theme.tres")
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
