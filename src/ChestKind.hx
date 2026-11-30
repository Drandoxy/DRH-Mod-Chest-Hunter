package mods.chest_hunter;

/** One chest type: its name in messages and its color. (A class: the game's mod compiler rejects typedef structures.) */
class ChestKind {
	public var gmId:Int = 0;
	public var rarity:String = "";
	/** "Common" for chests, "Royal Item Box" for item boxes. */
	public var name:String = "";
	public var plural:String = "";
	/** True for chests ("10 Common chests"), false for boxes ("10 Royal Item Boxes"). */
	public var isChest:Bool = true;
	public var color:Int = 0;
	/** -1 when the name has no colored glow. */
	public var glow:Int = -1;
	public var iconSwf:String = "";
	public var iconName:String = "";
	public var hasBackground:Bool = false;
	public var backgroundSwf:String = "";
	public var backgroundName:String = "";
	/** The inventory tile's icon (the art the grid shows) and its native size. */
	public var uiSwf:String = "";
	public var uiIcon:String = "";
	public var iconScale:Float = 72;

	public function new() {}
}
