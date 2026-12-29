package mods.chest_hunter;

/**
 * Auto keep / sell settings, per account, hero and weapon (for example BERSERKER / HERO_HEAVY_HAMMER). Modes:
 * "on" (auto keep all, the default for anything not set), "off" (no automatic action: keeps everything, as
 * without the mod) and "edit" (keep some; its rules come later). Saved in keep-settings.json in the mod's data
 * folder only when the player presses SAVE.
 */
class KeepSettings {
	public static inline var ON = "on";
	public static inline var OFF = "off";
	public static inline var EDIT = "edit";

	var path:String;
	var data:Dynamic;

	public function new(folder:String) {
		path = folder + "/keep-settings.json";
		data = {};
		try {
			if (sys.FileSystem.exists(path)) {
				var parsed:Dynamic = haxe.Json.parse(sys.io.File.getContent(path));
				if (parsed != null)
					data = parsed;
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not read the auto keep settings, starting from the defaults", error);
			data = {};
		}
	}

	static function child(parent:Dynamic, key:String, create:Bool):Dynamic {
		var value:Dynamic = Reflect.field(parent, key);
		if (value == null && create) {
			value = {};
			Reflect.setField(parent, key, value);
		}
		return value;
	}

	public function mode(account:String, hero:String, weapon:String):String {
		var a = child(data, account, false);
		var h = a == null ? null : child(a, hero, false);
		var m:Dynamic = h == null ? null : Reflect.field(h, weapon);
		var text = m == null ? "" : Std.string(m);
		// EDIT only opens the plan's popup: a plan saved as "edit" by 0.6.0 to 0.6.2 is ON.
		return text == OFF ? OFF : ON;
	}

	public function set(account:String, hero:String, weapon:String, value:String):Void {
		var h = child(child(data, account, true), hero, true);
		Reflect.setField(h, weapon, value);
	}

	/** The weapon's EDIT (keep some) rule; the defaults (auto keep all) when none was saved. */
	public function rule(account:String, hero:String, weapon:String):KeepRule {
		var r = new KeepRule();
		try {
			var a = child(data, account, false);
			var h = a == null ? null : child(a, hero, false);
			var e = h == null ? null : child(h, RULES, false);
			var raw:Dynamic = e == null ? null : Reflect.field(e, weapon);
			if (raw == null)
				return r;
			var action:Dynamic = Reflect.field(raw, "action");
			if (action != null && Std.string(action) == KeepRule.SELL)
				r.action = KeepRule.SELL;
			var all:Dynamic = Reflect.field(raw, "all");
			if (all != null && Std.string(all) == "off")
				r.all = "off";
			var list:Dynamic = Reflect.field(raw, "preferred");
			if (list != null) {
				var values:Array<Dynamic> = cast list;
				for (i in 0...values.length) {
					var key = values[i] == null ? "" : Std.string(values[i]);
					if (key != "" && r.preferred.indexOf(key) < 0)
						r.preferred.push(key);
				}
			}
			var min = Std.parseInt(Std.string(Reflect.field(raw, "min")));
			if (min != null)
				r.minimum = min < 1 ? 1 : min > 3 ? 3 : min;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not read a keep some rule, using the defaults", error);
			r = new KeepRule();
		}
		return r;
	}

	public function setRule(account:String, hero:String, weapon:String, r:KeepRule):Void {
		var e = child(child(child(data, account, true), hero, true), RULES, true);
		Reflect.setField(e, weapon, {
			action: r.action,
			all: r.all,
			preferred: r.preferred.copy(),
			min: r.minimum
		});
	}

	/** 1 when the last decide() kept the weapon for its preferred modifiers (a wanted weapon). */
	public var wanted(default, null) = 0;

	/** Why the last decide() decided as it did (for the log). */
	public var reason(default, null) = "";

	/** "keep" or "sell" for a weapon with these modifier keys (ModifierList.keysOf). */
	public function decide(account:String, hero:String, weapon:String, keys:Array<String>):String {
		wanted = 0;
		var m = mode(account, hero, weapon);
		if (m == OFF) {
			reason = "plan off";
			return KeepRule.KEEP;
		}
		var r = rule(account, hero, weapon);
		var verdict = r.decide(keys);
		reason = r.all != "off" || r.preferred.length == 0 ? r.describe() : r.matches(keys) + " of " + r.needed() + " needed preferred modifiers";
		// Kept for its preferred modifiers (keep some), not by a keep all plan: a wanted weapon.
		if (r.all == "off" && r.preferred.length > 0 && verdict == KeepRule.KEEP)
			wanted = 1;
		return verdict;
	}

	/** Under each hero: the EDIT rules by weapon. */
	static inline var RULES = "_rules";

	/** "Stop when receiving a wanted weapon?" for the account: "yes" (the default) or "no". */
	public function stopOnWanted(account:String):String {
		var a = child(data, account, false);
		var v:Dynamic = a == null ? null : Reflect.field(a, "_stopOnWanted");
		return v != null && Std.string(v) == "no" ? "no" : "yes";
	}

	/** Stored as text, not Bool: compiled mode can read Bools back from dynamic objects as numbers. */
	public function setStopOnWanted(account:String, value:String):Void {
		Reflect.setField(child(data, account, true), "_stopOnWanted", value == "no" ? "no" : "yes");
	}

	public function save():Bool {
		try {
			sys.io.File.saveContent(path, haxe.Json.stringify(data, null, "  "));
			return true;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not save the auto keep settings", error);
			return false;
		}
	}
}
