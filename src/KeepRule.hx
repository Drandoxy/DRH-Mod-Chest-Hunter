package mods.chest_hunter;

/**
 * The EDIT (keep some) rule of one weapon type for one hero. With ALL on, every weapon of the type is kept or
 * sold (the action). With ALL off, a weapon is kept when it has at least `minimum` of the preferred modifiers
 * (in any order) and sold otherwise; without any preferred modifier every weapon is kept. The preferred modifiers
 * stay saved while ALL is on.
 */
class KeepRule {
	public static inline var KEEP = "keep";
	public static inline var SELL = "sell";

	/** "keep" or "sell": what happens to every weapon of this type while all is "on". */
	public var action = KEEP;

	/** "on": the action applies to every weapon; "off": the preferred modifiers decide. */
	public var all = "on";

	/** Modifier types (DAMAGE, CRIT_CHANCE) and legendary modifiers (L:STAMINA). */
	public var preferred:Array<String> = [];

	/** Preferred modifiers a weapon needs to be kept (1 to 3). */
	public var minimum = 1;

	public function new() {}

	public function copy():KeepRule {
		var r = new KeepRule();
		r.action = action;
		r.all = all;
		r.preferred = preferred.copy();
		r.minimum = minimum;
		return r;
	}

	/** How many different preferred modifiers the weapon has. */
	public function matches(keys:Array<String>):Int {
		var count = 0;
		for (p in preferred)
			if (keys.indexOf(p) >= 0)
				count++;
		return count;
	}

	public function decide(keys:Array<String>):String {
		if (all != "off")
			return action;
		// Nothing to look for: a rule that is not finished never sells.
		if (preferred.length == 0)
			return KEEP;
		return matches(keys) >= needed() ? KEEP : SELL;
	}

	/** A legendary (extra) modifier is among the preferred ones. */
	public function hasExtra():Bool {
		for (p in preferred)
			if (p.indexOf(ModifierList.LEGENDARY) == 0)
				return true;
		return false;
	}

	/**
	 * The most preferred modifiers one weapon can have: up to 2 main (starred) ones and 1 extra (legendary) one,
	 * and never more than are ticked.
	 */
	public function reachable():Int {
		var extras = 0;
		for (p in preferred)
			if (p.indexOf(ModifierList.LEGENDARY) == 0)
				extras++;
		var mains = preferred.length - extras;
		return (mains > 2 ? 2 : mains) + (extras > 0 ? 1 : 0);
	}

	/**
	 * The count actually used: never more than a weapon can have of the ticked modifiers. A higher count would match
	 * no weapon at all and sell every one of them.
	 */
	public function needed():Int {
		var most = reachable();
		return minimum > most ? most : minimum;
	}

	public function describe():String {
		if (all != "off")
			return "auto " + action + " all";
		if (preferred.length == 0)
			return "keep all, no preferred modifiers";
		return "keep with " + needed() + "+ of " + preferred.length + " preferred [" + preferred.join(", ") + "]";
	}
}
