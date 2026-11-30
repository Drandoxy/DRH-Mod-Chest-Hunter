package mods.chest_hunter;

/**
 * The EDIT (keep some) rule of one weapon type for one hero. With ALL on, every weapon of the type is kept or
 * sold (the action). With ALL off, a weapon is kept when it has at least `minimum` of the preferred modifiers
 * (in any order) and sold otherwise. The preferred modifiers stay saved while ALL is on.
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
	 * The count actually used: a weapon has at most 2 main (starred) modifiers and 1 extra (legendary) one, so 3
	 * counts as 2 when no extra modifier is preferred (for example after APPLY FOR ALL WEAPONS from another weapon).
	 */
	public function needed():Int {
		return minimum >= 3 && !hasExtra() ? 2 : minimum;
	}

	public function describe():String {
		if (all != "off")
			return "auto " + action + " all";
		return "keep with " + needed() + "+ of " + preferred.length + " preferred [" + preferred.join(", ") + "]";
	}
}
