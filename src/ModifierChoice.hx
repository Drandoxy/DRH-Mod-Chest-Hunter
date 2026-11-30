package mods.chest_hunter;

/** One modifier a weapon type can roll, as listed in the keep some settings. */
class ModifierChoice {
	/** The modifier type (DAMAGE) or the legendary modifier with the L: prefix (L:STAMINA). */
	public var key:String = "";

	public var iconName:String = "";

	/** The game's description, with "X-Y" where the 1 star and 5 star versions differ. */
	public var description:String = "";

	/** 1 for legendary modifiers (no star levels). */
	public var legendary:Int = 0;

	public function new() {}
}
