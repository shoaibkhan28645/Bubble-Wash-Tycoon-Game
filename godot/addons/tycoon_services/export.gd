@tool
extends EditorExportPlugin
## The ad library (scripts/platform/admob.gd talks to it), its version of Google's ads, and the game's AdMob app id.
## Without the library's files (`npm run godot:plugins` makes them) the game is built without ads, and offers none.

const LIBRARIES := ["poing-godot-admob-ads-release.aar", "poing-godot-admob-core-release.aar"]
const DEPENDENCIES := ["com.google.android.gms:play-services-ads:24.9.0"]
const FOLDER := "res://addons/tycoon_services/bin/"
## Google's sample app, for test ads: an app without any id closes as it starts.
const TEST_APP := "ca-app-pub-3940256099942544~3347511713"


func _get_name() -> String:
	return "TycoonServices"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _has_libraries() -> bool:
	return LIBRARIES.all(func(file: String) -> bool: return FileAccess.file_exists(FOLDER + file))


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	if not _has_libraries():
		push_warning("No ad library in %s: building without ads (npm run godot:plugins)" % FOLDER)
		return []
	return LIBRARIES.map(func(file: String) -> String: return FOLDER + file)


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return DEPENDENCIES if _has_libraries() else []


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	if not _has_libraries():
		return ""
	return '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s"/>\n' % ProjectSettings.get_setting("tycoon/ads/app_id", TEST_APP)
