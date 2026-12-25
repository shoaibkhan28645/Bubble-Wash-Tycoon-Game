@tool
extends EditorExportPlugin
## The libraries for ads (scripts/platform/admob.gd talks to it) and purchases (scripts/platform/play_billing.gd), the
## versions of Google's own they need, and the game's AdMob app id. Without a library's files (`npm run godot:plugins`
## makes them) the game is built without ads or purchases, and offers none.

const ADS := {
	"files": ["poing-godot-admob-ads-release.aar", "poing-godot-admob-core-release.aar"],
	"needs": ["com.google.android.gms:play-services-ads:24.9.0"],
}
const PURCHASES := {
	"files": ["GodotGooglePlayBilling-release.aar"],
	"needs": ["com.android.billingclient:billing-ktx:9.1.0"],
}
const FOLDER := "res://addons/tycoon_services/bin/"
## Google's sample app, for test ads: an app without any id closes as it starts.
const TEST_APP := "ca-app-pub-3940256099942544~3347511713"


func _get_name() -> String:
	return "TycoonServices"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


static func _has(library: Dictionary) -> bool:
	return library.files.all(func(file: String) -> bool: return FileAccess.file_exists(FOLDER + file))


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for library: Dictionary in [ADS, PURCHASES]:
		if _has(library):
			out.append_array(library.files.map(func(file: String) -> String: return FOLDER + file))
		else:
			push_warning("%s isn't in %s: building without it (npm run godot:plugins)" % [library.files[0], FOLDER])
	return out


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for library: Dictionary in [ADS, PURCHASES]:
		if _has(library):
			out.append_array(library.needs)
	return out


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	if not _has(ADS):
		return ""
	return '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s"/>\n' % ProjectSettings.get_setting("tycoon/ads/app_id", TEST_APP)
