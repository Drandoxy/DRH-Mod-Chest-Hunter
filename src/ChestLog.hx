package mods.chest_hunter;

import account.ChestInfo;
import account.DBInventoryInfo;
import facade.DBFacade;

/**
 * Chest log: every chest request and reply of this mod, every server error the game's inventory reports
 * (also for the game's own UNLOCK and ABANDON), and each change of chest counts, keys and free storage.
 * Written to chest-hunter-log.txt in the mod's data folder (kept under 1 MB, the older half in .previous).
 */
class ChestLog {
	static inline var LIMIT = 1024 * 1024;

	var path:String;
	var write:String->Void;
	var lastState = "";
	var wrapped:DBInventoryInfo;
	var originalError:Dynamic;

	/** The last server error the inventory reported, with the time it came in. */
	public var lastError(default, null) = "";

	public var lastErrorAt(default, null) = 0.0;

	/**
	 * While the mod opens or abandons chests it handles server errors itself: the game's own error popup
	 * ("Error getting account info." with its spinner) is not shown then. Errors are still logged.
	 */
	public var quiet = false;

	public function new(dataFolder:String, write:String->Void) {
		this.write = write;
		path = dataFolder + "/chest-hunter-log.txt";
		try {
			if (!sys.FileSystem.exists(dataFolder))
				sys.FileSystem.createDirectory(dataFolder);
		} catch (error:Dynamic) {
			write("chest log: could not create the data folder: " + Std.string(error));
		}
	}

	public function add(message:String):Void {
		var line = Date.now().toString() + " " + message;
		write(message);
		try {
			if (sys.FileSystem.exists(path) && sys.FileSystem.stat(path).size > LIMIT) {
				var previous = path + ".previous";
				if (sys.FileSystem.exists(previous))
					sys.FileSystem.deleteFile(previous);
				sys.FileSystem.rename(path, previous);
			}
			var out = sys.io.File.append(path, false);
			out.writeString(line + "\n");
			out.close();
		} catch (error:Dynamic) {
			write("chest log: could not write the log file: " + Std.string(error));
		}
	}

	/**
	 * Logs server errors of the account's inventory requests (open, drop, keep chest and the rest). The game
	 * passes the error only to this callback, so the mod puts a small logger in front of it.
	 */
	public function watch(facade:DBFacade):Void {
		var inv = inventory(facade);
		if (inv == null || inv == wrapped)
			return;
		unwatch();
		try {
			var original:Dynamic = Reflect.field(inv, "mParseErrorCallback");
			if (original == null)
				return;
			var self = this;
			var logger = function(error:Dynamic) {
				self.serverError(error);
				if (original != null && !self.quiet)
					Reflect.callMethod(null, original, [error]);
			};
			Reflect.setField(inv, "mParseErrorCallback", logger);
			wrapped = inv;
			originalError = original;
			add("watching inventory server errors");
		} catch (error:Dynamic) {
			add("could not watch inventory server errors: " + Std.string(error));
		}
	}

	public function unwatch():Void {
		if (wrapped != null && originalError != null) {
			try
				Reflect.setField(wrapped, "mParseErrorCallback", originalError)
			catch (error:Dynamic)
				write("chest log: could not restore the inventory error callback: " + Std.string(error));
		}
		wrapped = null;
		originalError = null;
	}

	public function serverError(error:Dynamic):Void {
		var text = "unknown error";
		try {
			if (error != null) {
				var message:Dynamic = Reflect.getProperty(error, "message");
				text = message != null ? Std.string(message) : Std.string(error);
			}
		} catch (ignored:Dynamic) {
			text = "unreadable error";
		}
		lastError = text;
		lastErrorAt = haxe.Timer.stamp();
		add("SERVER ERROR: " + text);
	}

	/** Logs chest counts, keys and storage whenever they change (including the game's own opens and drops). */
	var lastSignature = "";

	/**
	 * Chest, key and storage counts: when they are the same as last time, the inventory has not changed and
	 * the full description (a walk over every chest per chest type) is not built again.
	 */
	static function signature(inv:DBInventoryInfo):String {
		var keyCount = 0;
		var keyList = inv.keys;
		for (i in 0...keyList.length) {
			var key = keyList[i];
			if (key != null) {
				var count:Int = cast key.count;
				keyCount += count;
			}
		}
		var limit:Int = cast inv.storageLimitWeapon;
		var used:Int = cast inv.unequippedWeaponCount;
		return inv.chests.length + ":" + keyList.length + ":" + keyCount + ":" + used + ":" + limit;
	}

	public function snapshot(facade:DBFacade, reason:String):Void {
		var inv = inventory(facade);
		if (inv == null)
			return;
		var sign = signature(inv);
		if (sign == lastSignature)
			return;
		lastSignature = sign;
		var state = describe(facade);
		if (state == "" || state == lastState)
			return;
		lastState = state;
		add(reason + ": " + state);
	}

	public static function inventory(facade:DBFacade):DBInventoryInfo {
		if (facade == null || facade.dbAccountInfo == null)
			return null;
		return facade.dbAccountInfo.inventoryInfo;
	}

	public static function describe(facade:DBFacade):String {
		var inv = inventory(facade);
		if (inv == null)
			return "";
		var parts:Array<String> = [];
		var chests:Array<String> = [];
		var seen:Array<Int> = [];
		var list = inv.chests;
		for (i in 0...list.length) {
			var chest:ChestInfo = list[i];
			var id:Int = cast chest.gmId;
			if (seen.indexOf(id) >= 0)
				continue;
			seen.push(id);
			chests.push(Chests.typeName(chest) + " x" + Chests.count(facade, id));
		}
		parts.push("chests " + (chests.length == 0 ? "none" : chests.join(", ")));
		var keys:Array<String> = [];
		var keyList = inv.keys;
		for (i in 0...keyList.length) {
			var key = keyList[i];
			if (key == null)
				continue;
			var chestId = key.gmKey == null ? "?" : Std.string(key.gmKey.ChestId);
			keys.push(chestId + ":" + key.count);
		}
		parts.push("keys " + keys.join(" "));
		var limit:Int = cast inv.storageLimitWeapon;
		var used:Int = cast inv.unequippedWeaponCount;
		parts.push("storage " + used + "/" + limit + " used, " + (limit - used) + " free");
		return parts.join(" | ");
	}
}
