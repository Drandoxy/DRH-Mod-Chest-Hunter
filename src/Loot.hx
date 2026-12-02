package mods.chest_hunter;

/** One result of opening chests: a weapon (one per tile), or an item counted by kind. */
class Loot {
	/** The weapon's row id in the inventory; 0 for items. */
	public var weaponId:Int = 0;
	/** The power-up (stackable) id; 0 for weapons. */
	public var stackableId:Int = 0;
	public var count:Int = 1;
	public var name:String = "";
	public var description:String = "";
	/** A third line for items ("EQUIP LIMIT : 9"). */
	public var extra:String = "";
	public var iconSwf:String = "";
	public var iconName:String = "";
	/**
	 * The weapon as it was when its chest opened. Replies to requests sent together can arrive out of order,
	 * and an older one can reload the inventory without this weapon for a moment, so the tile keeps it.
	 */
	public var item:account.ItemInfo = null;
	/** Keys: drawn centered and bigger in the tile, glowing in their chest type's color; -1 for other items. */
	public var glow:Int = -1;

	/** Weapons: 1 once auto sell sold it (the tile shows SOLD). */
	public var sold:Int = 0;

	public function new() {}

	public function isWeapon():Bool {
		return weaponId > 0;
	}

	public function isKey():Bool {
		return !isWeapon() && glow >= 0;
	}

	/** Gems ("50 Gems"): told apart by their picture or name. */
	public function isGem():Bool {
		return !isWeapon() && !isKey() && (Std.string(iconName) + " " + Std.string(name)).toLowerCase().indexOf("gem") >= 0;
	}
}
