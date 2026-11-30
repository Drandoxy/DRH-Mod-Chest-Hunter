package mods.chest_hunter;

import account.ChestInfo;
import facade.DBFacade;

/** Reads the account's chests: counts and row ids per chest type. */
class Chests {
	public static function kind(chest:ChestInfo):ChestKind {
		var rarity = chest.gmChestInfo == null ? "" : Std.string(chest.gmChestInfo.Rarity);
		var full = titleCase(chest.gmChestInfo == null ? "Chest" : Std.string(chest.gmChestInfo.Name));
		var isChest = rarity.indexOf("CONSUMABLE") != 0;
		var name = isChest ? titleCase(rarity) : full;
		// Rarity colors: Legendary purple, Rare gold, Uncommon blue, Common light brown, Royal grey with a
		// golden glow, the small item box plain grey with a white-grey glow.
		var color = 0xD9A066;
		var glow = -1;
		switch (rarity) {
			case "LEGENDARY":
				color = 0xB45CFF;
			case "RARE":
				color = 0xFFC21A;
			case "UNCOMMON":
				color = 0x42A5FF;
			case "COMMON":
				color = 0xD9A066;
			case "CONSUMABLE_ROYAL" | "CONSUMABLE_DAILY":
				color = 0xB4B4B4;
				glow = 0xFFC21A;
			default:
				color = 0x9E9E9E;
				glow = 0xE8E8E8;
		}
		var k = new ChestKind();
		k.gmId = cast chest.gmId;
		k.rarity = rarity;
		k.name = name;
		k.plural = isChest ? name : (name.substr(name.length - 3) == "Box" ? name + "es" : name + "s");
		k.isChest = isChest;
		k.color = color;
		k.glow = glow;
		k.iconSwf = chest.gmChestInfo == null ? "" : chest.gmChestInfo.IconSwf;
		k.iconName = chest.gmChestInfo == null ? "" : chest.gmChestInfo.IconName;
		k.hasBackground = chest.hasColoredBackground;
		k.backgroundSwf = chest.backgroundSwfPath;
		k.backgroundName = chest.backgroundIconName;
		k.uiSwf = chest.uiSwfFilepath == null ? "" : chest.uiSwfFilepath;
		k.uiIcon = chest.iconName == null ? "" : chest.iconName;
		k.iconScale = chest.iconScale;
		return k;
	}

	/** The color of a chest rarity (COMMON, UNCOMMON, RARE, LEGENDARY), the same as in the messages. */
	public static function rarityColor(rarity:String):Int {
		return switch (rarity) {
			case "LEGENDARY": 0xB45CFF;
			case "RARE": 0xFFC21A;
			case "UNCOMMON": 0x42A5FF;
			default: 0xD9A066;
		}
	}

	public static function typeName(chest:ChestInfo):String {
		return chest.gmChestInfo == null ? "chest " + chest.gmId : Std.string(chest.gmChestInfo.Name);
	}

	/** Row ids of every chest of this type in the inventory, skipping rows with a request already pending. */
	public static function ids(facade:DBFacade, gmId:Int):Array<Int> {
		var result:Array<Int> = [];
		var inv = ChestLog.inventory(facade);
		if (inv == null)
			return result;
		var list = inv.chests;
		for (i in 0...list.length) {
			var chest:ChestInfo = list[i];
			if (chest == null || (cast chest.gmId : Int) != gmId || chest.isFromDungeonSummary())
				continue;
			var rows = chest.databaseIds;
			if (rows.length == 0) {
				add(result, cast chest.databaseId, inv);
				continue;
			}
			for (r in 0...rows.length)
				add(result, cast rows[r], inv);
		}
		return result;
	}

	static function add(result:Array<Int>, id:Int, inv:account.DBInventoryInfo):Void {
		if (id <= 0 || result.indexOf(id) >= 0)
			return;
		if (inv.isChestRequestPending(cast id))
			return;
		result.push(id);
	}

	/** Item boxes (small and royal; the game's own list): opened with coins at the server, no key bought. */
	public static function isItemBox(gmId:Int):Bool {
		return uI.hud.UIHud.isThisAConsumbleChestId(gmId);
	}

	/** Keys owned that open this chest type. */
	public static function keys(facade:DBFacade, gmId:Int):Int {
		var inv = ChestLog.inventory(facade);
		if (inv == null)
			return 0;
		var total = 0;
		var list = inv.keys;
		for (i in 0...list.length) {
			var key = list[i];
			if (key != null && key.gmKey != null && (cast key.gmKey.ChestId : Int) == gmId)
				total = total + (cast key.count : Int);
		}
		return total;
	}

	static function keyInfo(facade:DBFacade, gmId:Int):account.KeyInfo {
		var inv = ChestLog.inventory(facade);
		if (inv == null)
			return null;
		var list = inv.keys;
		for (i in 0...list.length) {
			var key = list[i];
			if (key != null && key.gmKey != null && (cast key.gmKey.ChestId : Int) == gmId)
				return key;
		}
		return null;
	}

	/** The game's key offer for this chest type (what its BUY KEY with coins buys); 0 when there is none. */
	public static function keyOfferId(facade:DBFacade, gmId:Int):Int {
		var key = keyInfo(facade, gmId);
		return key == null || key.gmKeyOffer == null ? 0 : (cast key.gmKeyOffer.Id : Int);
	}

	/** The coin price of one key for this chest type; 0 when unknown. */
	public static function keyPrice(facade:DBFacade, gmId:Int):Int {
		var key = keyInfo(facade, gmId);
		return key == null || key.gmKeyOffer == null ? 0 : Std.int(key.gmKeyOffer.Price);
	}

	public static function count(facade:DBFacade, gmId:Int):Int {
		return ids(facade, gmId).length;
	}

	public static function titleCase(text:String):String {
		var words = text.split("_").join(" ").toLowerCase().split(" ");
		var out:Array<String> = [];
		for (w in words)
			if (w.length > 0)
				out.push(w.charAt(0).toUpperCase() + w.substr(1));
		return out.join(" ");
	}
}
