package mods.chest_hunter;

import account.ItemInfo;
import facade.DBFacade;
import facade.GameMasterLocale;
import gameMasterDictionary.GMLegendaryModifier;
import gameMasterDictionary.GMModifier;

/** The modifiers a weapon type can roll (game data), and the ones a weapon has. */
class ModifierList {
	public static inline var LEGENDARY = "L:";

	/**
	 * Every modifier type any version of the weapon (by name) can roll, in the game's order, then the
	 * legendary modifiers (any legendary weapon can roll each of them).
	 */
	public static function choicesFor(f:DBFacade, weaponName:String):Array<ModifierChoice> {
		var types:Array<String> = [];
		var weapons = f.gameMaster.WeaponItems;
		for (i in 0...weapons.length) {
			var w = weapons[i];
			if (w == null || Std.string(w.Name) != weaponName || w.PotentialModifiers == null)
				continue;
			for (j in 0...w.PotentialModifiers.length) {
				var m = w.PotentialModifiers[j];
				if (m != null && types.indexOf(Std.string(m.Type)) < 0)
					types.push(Std.string(m.Type));
			}
		}
		var list:Array<ModifierChoice> = [];
		var done:Array<String> = [];
		var all = f.gameMaster.Modifiers;
		for (i in 0...all.length) {
			var m = all[i];
			if (m == null)
				continue;
			var type = Std.string(m.Type);
			if (types.indexOf(type) < 0 || done.indexOf(type) >= 0)
				continue;
			done.push(type);
			var choice = normal(f, type);
			if (choice != null)
				list.push(choice);
		}
		var legendary = f.gameMaster.LegendaryModifiers;
		for (i in 0...legendary.length) {
			var m:GMLegendaryModifier = legendary[i];
			if (m == null)
				continue;
			var choice = new ModifierChoice();
			choice.key = LEGENDARY + m.Constant;
			choice.iconName = m.IconName;
			choice.description = text("LEGENDARY_MODIFIER_DESCRIPTION", m.Constant, m.Description);
			choice.legendary = 1;
			list.push(choice);
		}
		return list;
	}

	/** One modifier type: the icon, and the description of its 1 star and 5 star versions combined. */
	static function normal(f:DBFacade, type:String):ModifierChoice {
		var low:GMModifier = null;
		var high:GMModifier = null;
		var all = f.gameMaster.Modifiers;
		for (i in 0...all.length) {
			var m = all[i];
			if (m == null || Std.string(m.Type) != type)
				continue;
			if (low == null || m.Level < low.Level)
				low = m;
			if (high == null || m.Level > high.Level)
				high = m;
		}
		if (low == null)
			return null;
		var choice = new ModifierChoice();
		choice.key = type;
		choice.iconName = low.IconName;
		var first = text("MODIFIER_DESCRIPTION", low.Constant, low.Description);
		var last = text("MODIFIER_DESCRIPTION", high.Constant, high.Description);
		choice.description = range(first, last);
		return choice;
	}

	static function text(group:String, constant:String, fallback:String):String {
		var value:String = null;
		try
			value = GameMasterLocale.getGameMasterSubString(group, constant)
		catch (error:Dynamic)
			ErrorLog.report("Could not read a modifier description", error);
		if (value == null || value == "")
			value = fallback == null ? "" : fallback;
		return value;
	}

	/**
	 * "Deals 10% extra damage!" and "Deals 50% extra damage!" become "Deals 10-50% extra damage!". When the
	 * words differ too (for example "pierces through first enemy" and "pierce through first five enemies"),
	 * the best version's text is shown.
	 */
	public static function range(low:String, high:String):String {
		if (low == high)
			return low;
		var a = split(low);
		var b = split(high);
		if (a.length != b.length)
			return high;
		var out = "";
		for (i in 0...a.length) {
			if (i % 2 == 0) {
				if (a[i] != b[i])
					return high;
				out = out + a[i];
			} else {
				out = out + (a[i] == b[i] ? a[i] : a[i] + "-" + b[i]);
			}
		}
		return out;
	}

	/** Text and numbers in turn: text, number, text, ..., text (the text parts may be empty). */
	static function split(value:String):Array<String> {
		var out:Array<String> = [""];
		var i = 0;
		while (i < value.length) {
			var c = value.charAt(i);
			var inNumber = out.length % 2 == 0;
			var digit = isDigit(c);
			var dot = c == "." && inNumber && i + 1 < value.length && isDigit(value.charAt(i + 1));
			if (digit || dot) {
				if (!inNumber)
					out.push("");
			} else if (inNumber) {
				out.push("");
			}
			out[out.length - 1] = out[out.length - 1] + c;
			i++;
		}
		if (out.length % 2 == 0)
			out.push("");
		return out;
	}

	static function isDigit(c:String):Bool {
		return c >= "0" && c <= "9";
	}

	/** The weapon's modifiers as rule keys: types (DAMAGE) and its legendary modifier (L:STAMINA). */
	public static function keysOf(f:DBFacade, item:ItemInfo):Array<String> {
		var keys:Array<String> = [];
		if (item == null)
			return keys;
		var mods = item.modifiers;
		if (mods != null)
			for (i in 0...mods.length) {
				var m = mods[i];
				if (m != null && keys.indexOf(Std.string(m.Type)) < 0)
					keys.push(Std.string(m.Type));
			}
		if (item.legendaryModifier > 0) {
			var raw:Dynamic = f.gameMaster.legendaryModifiersById.itemFor(item.legendaryModifier);
			var legendary:GMLegendaryModifier = Std.isOfType(raw, GMLegendaryModifier) ? raw : null;
			if (legendary != null)
				keys.push(LEGENDARY + legendary.Constant);
		}
		return keys;
	}
}
