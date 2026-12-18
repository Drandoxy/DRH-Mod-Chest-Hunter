package mods.chest_hunter;

import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.SwfAsset;
import brain.uI.UIButton;
import facade.DBFacade;
import facade.GameMasterLocale;
import facade.Locale;
import gameMasterDictionary.GMNpc;
import gameMasterDictionary.GMOffer;
import gameMasterDictionary.GMStackable;
import openfl.display.DisplayObject;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.FocusEvent;
import openfl.events.KeyboardEvent;
import openfl.filters.BitmapFilter;
import openfl.geom.Rectangle;
import openfl.text.TextField;

/**
 * Abandon more and Open more: a popup to pick how many chests of one type to abandon or open, then the
 * requests go out 3 at a time and a final popup shows the result (for opening: every weapon and item gained).
 * Abandoning asks for a confirmation first.
 */
class Hunter {
	static inline var REPLY_TIMEOUT = 40.0;

	/** Requests that may fail in a row because of the connection before the run stops. */
	static inline var LOST_LIMIT = 5;

	/**
	 * "did not award anything" answers in a row before giving up, while some reward of the box still has room
	 * (each answer is quick; when every reward is at its stack limit the run stops at once).
	 */
	static inline var NO_AWARD_LIMIT = 100;

	/** OPEN is disabled when weapon storage has no free place (the run also stops when it is full), unless Full Inventory is on. */
	static inline var STORAGE_LIMIT = true;

	/** Drop requests waiting for the server at the same time. */
	static inline var PARALLEL = 3;

	/** The game's event for a new account reply: every open screen refreshes on it. */
	static inline var REFRESH_EVENT = "DB_ACCOUNT_INFO_RESPONSE";

	var facade:Void->DBFacade;
	var log:ChestLog;
	var refreshInventory:Void->Void;
	var inventory:Void->Dynamic;
	var popups:Array<Popup> = [];

	var kind:ChestKind;
	var value = 1;
	var max = 1;
	/** All chests of the picked type in the inventory (shown under the chest picture). */
	var owned = 0;
	/** Weapon storage has no free place: OPEN is disabled. */
	var storageFull = false;
	/** Whether the Full Inventory mod is active (set by Main). */
	public var fullInventoryActive:Void->Bool;
	var number:TextField;
	var numberRect:Rectangle;
	// + and MAX turn grey at the limit; pressing them then says why (limitReason).
	var plusRect:Rectangle;
	var maxRect:Rectangle;
	var plusButton:UIButton;
	var maxButton:UIButton;
	var resetButton:UIButton;
	var minusButton:UIButton;
	var settingsButton:UIButton;
	var bigText = 20.;
	var smallText = 14.;
	var atLimit = -1;
	var limitReason = "";
	var limitNote:Sprite;
	var abandonButton:UIButton;
	var pickerButtons:Array<UIButton> = [];
	var loader:AssetLoadingComponent;
	var picker:Popup;
	/** The picker is for opening (true) or abandoning (false). */
	var opening = false;

	// The abandon run.
	var queue:Array<Int> = [];
	var target = 0;
	var done = 0;
	var failure = "";
	// Requests waiting for the server's answer, and when each was sent.
	var inFlight:Array<Int> = [];
	var inFlightSince:Array<Float> = [];
	var dropped:Array<Int> = [];
	var sendNext = false;
	var progress:Popup;
	var progressBox:openfl.display.Sprite;
	var runStarted = 0.0;
	/** STOP on the progress popup: when it was pressed (0 = not), and the button. */
	var stopAt = 0.0;
	var stopButton:UIButton;

	/** After STOP, the results show once the requests already sent answer, or after this long at most. */
	static inline var STOP_WAIT = 3.0;
	// The open run: what the chests gave, and the hero the chests are opened for.
	var runOpen = false;
	var loot:Array<Loot> = [];
	var heroAvatar = 0;
	var heroSkin = 0;
	var heroInfo:account.AvatarInfo;
	// Keys: the ones owned at the start are used first, then one key is bought with coins per further chest.
	var keysAtStart = 0;
	var opensSent = 0;
	var buysPending = 0;
	var keysBought = 0;
	var coinsSpent = 0;
	var keyOfferId = 0;
	var keyPrice = 0;
	/** Item box rows opened without a key: the server charges the key's coins when it opens them. */
	var chargedRows:Array<Int> = [];
	/** "did not award anything" answers in a row (a reward the inventory cannot hold, for example 99 of it). */
	var noAwardInARow = 0;
	/** Rows sent in this run (never sent twice) and rows the server said no longer exist. */
	var sentRows:Array<Int> = [];
	var goneRows:Array<Int> = [];
	var noAwardTotal = 0;
	/** Requests lost to the connection in a row, and the rows to open again whose key is already owned. */
	var lostInARow = 0;
	var keyRows:Array<Int> = [];
	var results:Results;
	var resultsPopup:Popup;

	public var busy(default, null) = false;

	/** Auto keep / sell settings (set by Main) and their editor while it is open. */
	public var keepSettings:KeepSettings;

	var keepEditor:KeepEditor;

	// Auto sell during an open run: the hero's settings, the weapon names of that hero (to find each weapon's
	// settings), sales waiting for the server, and weapons whose data was not in the inventory yet.
	var keepAccount = "";
	var keepHero = "";
	var keepNames:Array<String> = [];
	var keepConstants:Array<String> = [];
	var sellIds:Array<Int> = [];
	var sellSince:Array<Float> = [];
	var soldCount = 0;
	var soldCoins = 0;
	var sellFailed = 0;
	var unjudged:Array<Loot> = [];

	public function new(facade:Void->DBFacade, log:ChestLog, refreshInventory:Void->Void, inventory:Void->Dynamic) {
		this.inventory = inventory;
		this.facade = facade;
		this.log = log;
		this.refreshInventory = refreshInventory;
	}

	/** True while one of the mod's popups is open or chests are being abandoned. */
	public function active():Bool {
		if (busy)
			return true;
		for (p in popups)
			if (p.open())
				return true;
		return false;
	}

	public function frame(now:Float):Void {
		var kept:Array<Popup> = [];
		for (p in popups) {
			p.frame();
			if (p.open())
				kept.push(p);
		}
		popups = kept;
		// Closed some other way (Escape or the controller's back button): drop the picker's controls too.
		if (picker != null && !picker.open())
			clearPicker();
		if (resultsPopup != null && !resultsPopup.open())
			closeResults();
		// Closed with Escape or the controller's back button: release the editor's pop-ups too.
		if (keepEditor != null && !keepEditor.isOpen()) {
			keepEditor.dispose();
			keepEditor = null;
		}
		if (keepEditor != null)
			keepEditor.frame();
		if (!busy)
			return;
		// STOP pressed and some answer is still missing after STOP_WAIT: show the results anyway.
		if (stopAt > 0 && now - stopAt > STOP_WAIT && (inFlight.length > 0 || sellIds.length > 0)) {
			log.add((runOpen ? "open" : "abandon") + ": " + inFlight.length + " requests and " + sellIds.length
				+ " sales still unanswered " + STOP_WAIT + " s after STOP; showing the results");
			inFlight = [];
			inFlightSince = [];
			sellIds = [];
			sellSince = [];
			sendNext = true;
		}
		var i = inFlight.length - 1;
		while (i >= 0) {
			if (now - inFlightSince[i] > REPLY_TIMEOUT) {
				log.add("abandon: no server reply for chest row " + inFlight[i] + " after " + Std.int(REPLY_TIMEOUT) + " s; stopping");
				if (failure == "")
					failure = "the server did not answer";
				inFlight.splice(i, 1);
				inFlightSince.splice(i, 1);
				sendNext = true;
			}
			i--;
		}
		var s = sellIds.length - 1;
		while (s >= 0) {
			if (now - sellSince[s] > REPLY_TIMEOUT) {
				log.add("sell: no server reply for weapon " + sellIds[s] + " after " + Std.int(REPLY_TIMEOUT) + " s; counted as kept");
				sellFailed++;
				sellIds.splice(s, 1);
				sellSince.splice(s, 1);
				sendNext = true;
			}
			s--;
		}
		if (sendNext) {
			sendNext = false;
			send(now);
		}
	}

	function show(p:Popup):Popup {
		popups.push(p);
		return p;
	}

	// ---- Open more ----

	/**
	 * Open more: the same picker as Abandon more, up to the number of chests and keys owned. Chests are opened
	 * without the reveal animation (no reveal popup at all), 3 at a time, and everything they give is kept.
	 * The run stops when weapon storage is full (never with Full Inventory on), the keys run out, or the server
	 * reports an error.
	 */
	/** fromPopup: opened again from the confirmation's CANCEL, while that popup is still closing. */
	public function openMore(chest:ChestKind, start:Int = 1, fromPopup:Bool = false):Void {
		if (busy || (!fromPopup && active()))
			return;
		storageFull = false;
		var f = facade();
		var available = Chests.count(f, chest.gmId);
		var keys = Chests.keys(f, chest.gmId);
		var price = Chests.keyPrice(f, chest.gmId);
		var coins = Std.int(f.dbAccountInfo.basicCurrency);
		var affordable = price > 0 && Chests.keyOfferId(f, chest.gmId) > 0 ? Std.int(coins / price) : 0;
		log.add("open more opened for " + chest.name + ": " + available + " chests, " + keys + " keys, " + coins + " coins, key price " + price
			+ (fullInventory() ? ", Full Inventory on" : "") + " | " + ChestLog.describe(f));
		if (available <= 0)
			return;
		// As many as the chests owned, or the keys owned plus the keys the coins can buy, whichever is smaller.
		var limit = keys + affordable;
		// Weapon chests and item boxes: no free place at all disables OPEN (the same rule as openBlock, so a run
		// that can be confirmed can also start). Otherwise any number can be picked: auto sell frees places during
		// the run, and the run stops by itself if storage fills up. With Full Inventory there is no storage check.
		if (STORAGE_LIMIT && !fullInventory()) {
			var inv = ChestLog.inventory(f);
			// No free place: the picker opens with its OPEN button disabled and says why.
			if (inv == null || !roomToOpen(inv, chest.gmId, 0))
				storageFull = true;
		}
		if (limit <= 0) {
			show(Popup.one(f, "CHEST_HUNTER_NO_KEYS", "OK", null, function(p:Popup) {
				p.setTitle("Open", Look.GREEN, " more");
				rows(p, [
					[new Segment("You have no keys for", p.messageColor(), p.messageFilters())],
					[new Segment(chest.plural, chest.color, kindFilters(chest, p))],
					[new Segment("and not enough coins to buy one", p.messageColor(), p.messageFilters())]
				], 1, true);
			}));
			return;
		}
		kind = chest;
		opening = true;
		owned = available;
		max = available < limit ? available : limit;
		var what = Chests.isItemBox(chest.gmId) ? "item box" : "weapon chest";
		limitReason = available <= limit ? "You don't have more of this type of " + what
			: "You don't have enough coins to open more of this type of " + what;
		value = clamp(start);
		picker = show(Popup.two(f, "CHEST_HUNTER_OPEN", verb() + value, function() confirmOpen(), "CANCEL", function() closePicker(), buildPicker));
	}

	/** "You're going to OPEN / 10 COMMON CHESTS / uses 3 keys / buys 7 keys for 7000 coins / PROCEED?" */
	function confirmOpen():Void {
		if (storageFull)
			return;
		var chosen = value;
		var chest = kind;
		clearPicker();
		var f = facade();
		var keys = Chests.keys(f, chest.gmId);
		var use = chosen < keys ? chosen : keys;
		var buy = chosen - use;
		var cost = buy * Chests.keyPrice(f, chest.gmId);
		show(Popup.two(f, "CHEST_HUNTER_OPEN_CONFIRM", "CONFIRM", function() startRun(chest, chosen, true), "CANCEL", function() openMore(chest, chosen, true),
			function(p:Popup) {
				p.setTitle("Open", Look.GREEN, " more");
				p.swapButtons();
				var normal = p.messageColor();
				var filters = p.messageFilters();
				var glowing = filters.copy();
				glowing.push(Look.yellowGlow(p.title == null ? Look.YELLOW : p.title.textColor));
				var list:Array<Array<Segment>> = [
					[new Segment("You're going to ", normal, filters), new Segment("Open", Look.GREEN, glowing)],
					amountSegments(chest, chosen, p, "")
				];
				// The price on its own row: "FOR 3 KEYS AND 35 000 COINS", "FOR 3 KEYS" or "FOR 50 000 COINS".
				var price:Array<Segment> = [new Segment("For ", normal, filters)];
				// Keys in the chest type's color, coins in gold.
				if (use > 0) {
					price.push(new Segment(use + (use == 1 ? " key" : " keys"), chest.color, kindFilters(chest, p)));
					if (cost > 0)
						price.push(new Segment(" and ", normal, filters));
				}
				if (cost > 0)
					price.push(new Segment(Look.thousands(cost) + " coins", Look.YELLOW, filters));
				list.push(price);
				list.push([new Segment("Proceed?", normal, filters)]);
				rows(p, list, 1);
			}));
	}

	/** The selected hero's auto keep / sell settings, on top of the picker. */
	function openSettings():Void {
		if (keepSettings == null || (keepEditor != null && keepEditor.isOpen()))
			return;
		if (!resolveHero() || heroInfo == null)
			return;
		keepEditor = new KeepEditor(facade(), keepSettings, log);
		keepEditor.open(heroInfo, show, inventory());
	}

	function verb():String {
		return opening ? "OPEN " : "ABANDON ";
	}

	/** The hero the chests are opened for: the one picked on the inventory screen, as the game's UNLOCK does. */
	function resolveHero():Bool {
		var f = facade();
		var inv = ChestLog.inventory(f);
		if (inv == null)
			return false;
		var avatar:account.AvatarInfo = null;
		try {
			var screen:Dynamic = inventory();
			var heroPicker:Dynamic = screen == null ? null : Reflect.field(screen, "mHeroWithEquipPicker");
			var hero:Dynamic = heroPicker == null ? null : Reflect.getProperty(heroPicker, "currentlySelectedHero");
			if (hero != null)
				avatar = inv.getAvatarInfoForHeroType(cast Reflect.getProperty(hero, "Id"));
		} catch (error:Dynamic) {
			ErrorLog.report("Could not read the selected hero", error);
		}
		if (avatar == null)
			avatar = f.dbAccountInfo.activeAvatarInfo;
		if (avatar == null)
			return false;
		heroInfo = avatar;
		heroAvatar = cast avatar.id;
		heroSkin = cast avatar.skinId;
		return true;
	}

	/** The first reward rewardRoom found with room (for the log). */
	var roomFor = "";

	static inline var FULL_REWARDS = "every reward of this box is at its max stack (due to full inventory)";

	/**
	 * 1 when some reward the chest can roll (the game data's drop table) still fits under its stack limit, 0 when
	 * every one is full, -1 when unknown (no drop table, or a reward that is not a stack).
	 */
	function rewardRoom(chestId:Int):Int {
		roomFor = "";
		try {
			var f = facade();
			var json:Dynamic = f.gameMaster.mGameMasterJson;
			var rates:Array<Dynamic> = json == null ? null : cast Reflect.field(json, "ChestDropRates");
			if (rates == null)
				return -1;
			var row:Dynamic = null;
			for (r in rates)
				if (r != null && toNumber(Reflect.field(r, "Id")) == chestId) {
					row = r;
					break;
				}
			if (row == null)
				return -1;
			var inv = ChestLog.inventory(f);
			var rewards = 0;
			for (field in Reflect.fields(row)) {
				if (field.indexOf("id_") != 0)
					continue;
				var weight = Std.parseFloat(Std.string(Reflect.field(row, field)));
				if (Math.isNaN(weight) || weight <= 0)
					continue;
				var offerId = Std.parseInt(field.substr(3));
				if (offerId == null || offerId <= 1)
					return -1;
				var raw:Dynamic = f.gameMaster.offerById.itemFor(offerId);
				var offer:GMOffer = Std.isOfType(raw, GMOffer) ? raw : null;
				if (offer == null || offer.Details == null || offer.Details.length == 0)
					return -1;
				for (i in 0...offer.Details.length) {
					var detail = offer.Details[i];
					if (detail.StackableId == 0)
						return -1;
					var rawStack:Dynamic = f.gameMaster.stackableById.itemFor(detail.StackableId);
					var stack:GMStackable = Std.isOfType(rawStack, GMStackable) ? rawStack : null;
					if (stack == null || stack.StackLimit == 0)
						return -1;
					var owned = inv == null ? null : inv.getStackableByStackId(cast detail.StackableId);
					var have:Int = owned == null ? 0 : cast owned.count;
					var count:Int = detail.StackableCount == 0 ? 1 : cast detail.StackableCount;
					if (have + count <= (cast stack.StackLimit : Int)) {
						roomFor = Std.string(stack.Constant) + " " + have + "+" + count + "/" + stack.StackLimit + " (offer " + offerId + ")";
						return 1;
					}
					rewards++;
				}
			}
			return rewards > 0 ? 0 : -1;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not check the rewards' room", error);
			return -1;
		}
	}

	/** Why no further chest can be opened right now ("" when one can). */
	function openBlock(inv:account.DBInventoryInfo):String {
		if (Chests.isItemBox(kind.gmId) && rewardRoom(kind.gmId) == 0)
			return FULL_REWARDS;
		var keyOwned = queue.length > 0 && keyRows.indexOf(queue[0]) >= 0;
		if (!keyOwned && opensSent >= keysAtStart) {
			if (keyOfferId <= 0 || keyPrice <= 0)
				return "no keys left";
			var coins = Std.int(facade().dbAccountInfo.basicCurrency);
			if (coins - keyPrice * buysPending < keyPrice)
				return "not enough coins for another key";
		}
		if (!fullInventory() && !roomToOpen(inv, kind.gmId, inFlight.length))
			return "weapon storage is full";
		return "";
	}

	/** Full Inventory is on: chests open past the weapon storage limit (the server accepts it), so no storage check. */
	function fullInventory():Bool {
		return fullInventoryActive != null && fullInventoryActive();
	}

	/**
	 * Room for one more open with `waiting` requests still unanswered. Each open may add a weapon: never more
	 * requests than free places; with none waiting, the game's own check (it also allows the last chest of a stack).
	 */
	static function roomToOpen(inv:account.DBInventoryInfo, gmId:Int, waiting:Int):Bool {
		var free = Std.int(inv.storageLimitWeapon) - Std.int(inv.unequippedWeaponCount);
		return free - waiting > 0 || (waiting == 0 && inv.hasRoomToOpenChest(cast gmId));
	}

	/** Opens with a key owned, or first buys one with coins (the game's own key purchase) and then opens. */
	function openOne(inv:account.DBInventoryInfo, id:Int, errorsBefore:Float):Void {
		// Sent again after a lost request: its key was already there.
		if (keyRows.remove(id)) {
			openRequest(inv, id, errorsBefore);
			return;
		}
		var buyFirst = opensSent >= keysAtStart;
		opensSent++;
		if (!buyFirst) {
			openRequest(inv, id, errorsBefore);
			return;
		}
		// Item boxes have no key to buy: the server refuses the key offer ("charged when its item box is
		// opened") and takes the coins when the box is opened without a key.
		if (Chests.isItemBox(kind.gmId)) {
			buysPending++;
			chargedRows.push(id);
			log.add("open: item box row " + id + " opened with coins (" + keyPrice + " coins, " + Std.int(facade().dbAccountInfo.basicCurrency)
				+ " coins now)");
			openRequest(inv, id, errorsBefore);
			return;
		}
		buysPending++;
		log.add("open: buying a key for chest row " + id + " (" + keyPrice + " coins, " + Std.int(facade().dbAccountInfo.basicCurrency) + " coins now)");
		account.StoreServices.purchaseOffer(facade(), cast keyOfferId, function(details:Dynamic) {
			buysPending--;
			keysBought++;
			coinsSpent = coinsSpent + keyPrice;
			if (!busy)
				return;
			var at = inFlight.indexOf(id);
			if (at < 0)
				return;
			inFlightSince[at] = haxe.Timer.stamp();
			log.add("open: key bought for chest row " + id + " (" + Std.int(facade().dbAccountInfo.basicCurrency) + " coins left)");
			try
				openRequest(ChestLog.inventory(facade()), id, errorsBefore)
			catch (error:Dynamic) {
				log.add("open: request for chest row " + id + " failed to start: " + Std.string(error));
				if (failure == "")
					failure = "the request could not be sent";
				opened(id, false, null, errorsBefore);
			}
		}, function(error:Dynamic) {
			buysPending--;
			var text = "unknown error";
			try {
				var message:Dynamic = error == null ? null : Reflect.getProperty(error, "message");
				text = message != null ? Std.string(message) : Std.string(error);
			} catch (ignored:Dynamic) {
				text = "unreadable error";
			}
			log.add("open: buying a key for chest row " + id + " FAILED: " + text);
			var at = inFlight.indexOf(id);
			if (!busy || at < 0)
				return;
			if (isLost(text) && failure == "") {
				inFlight.splice(at, 1);
				inFlightSince.splice(at, 1);
				retryLost(id, text, false);
				return;
			}
			if (failure == "")
				failure = "could not buy a key: " + text;
			opened(id, false, null, errorsBefore);
		}, 0, false);
	}

	function openRequest(inv:account.DBInventoryInfo, id:Int, errorsBefore:Float):Void {
		var free = Std.int(inv.storageLimitWeapon) - Std.int(inv.unequippedWeaponCount);
		log.add("open: chest row " + id + " sent (" + inFlight.length + " waiting, " + free + " free storage, "
			+ Chests.keys(facade(), kind.gmId) + " keys)");
		inv.openChest(cast id, cast heroAvatar, cast heroSkin, function(row:Dynamic, details:Dynamic) {
			opened(id, true, details, errorsBefore);
		}, Reflect.makeVarArgs(function(args:Array<Dynamic>) {
			// DRH 20 gives the error only here for a reward that did not fit (code -537) or too few coins (-1501);
			// older versions give it only to the inventory's error callback, which ChestLog listens to.
			if (args.length > 0 && args[0] != null)
				log.serverError(args[0]);
			opened(id, false, null, errorsBefore);
		}));
	}

	/** The connection lost the request (no answer, or the server was briefly down), rather than the server refusing it. */
	static function isLost(reason:String):Bool {
		var text = reason.toLowerCase();
		for (part in ["timeout", "timed out", "couldn't connect", "could not connect", "couldn't resolve", "could not resolve", "receiving data",
			"sending data", "unexpected http response: 5"])
			if (text.indexOf(part) >= 0)
				return true;
		return false;
	}

	/** Opens the chest again after the others, or stops the run after LOST_LIMIT lost requests in a row. */
	function retryLost(id:Int, reason:String, keyOwned:Bool):Void {
		lostInARow++;
		log.add("open: chest row " + id + " request lost (" + reason + "), " + lostInARow + " in a row");
		if (lostInARow >= LOST_LIMIT) {
			if (failure == "")
				failure = "the server did not answer";
		} else {
			if (keyOwned)
				keyRows.push(id);
			queue.push(id);
		}
		sendNext = true;
	}

	function opened(id:Int, ok:Bool, details:Dynamic, errorsBefore:Float):Void {
		var at = inFlight.indexOf(id);
		if (!busy || at < 0)
			return;
		var charged = chargedRows.indexOf(id);
		if (charged >= 0) {
			chargedRows.splice(charged, 1);
			buysPending--;
			if (ok) {
				keysBought++;
				coinsSpent = coinsSpent + keyPrice;
			}
		}
		var ms = Std.int((haxe.Timer.stamp() - inFlightSince[at]) * 1000);
		inFlight.splice(at, 1);
		inFlightSince.splice(at, 1);
		if (!ok) {
			var reason = log.lastErrorAt > errorsBefore ? log.lastError : "server error";
			// The server rolled a reward the inventory cannot take (stack already full). It keeps the chest and
			// charges nothing (seen: 560 boxes -> 555 after 5 opens, coins taken 5 times), so open it again.
			// A chest already opened or dropped that an older reply had put back into the inventory list: it is not
			// there any more, so it leaves the list and the next chest of this type takes its place.
			if (reason.indexOf("Failed to get Chest") >= 0) {
				goneRows.push(id);
				removeRow(id);
				var next = replacement();
				log.add("open: chest row " + id + " no longer exists (" + reason + "); "
					+ (next > 0 ? "opening row " + next + " instead" : "no other chest of this type left"));
				if (next > 0)
					queue.push(next);
				else if (failure == "")
					failure = "no more chests of this type";
				sendNext = true;
				return;
			}
			if (reason.indexOf("did not award anything") >= 0) {
				noAwardInARow++;
				noAwardTotal++;
				// Item boxes: stop at once when every reward the box can roll is at its stack limit; while some
				// reward still has room, open it again (up to NO_AWARD_LIMIT times in a row).
				var room = Chests.isItemBox(kind.gmId) ? rewardRoom(kind.gmId) : -1;
				log.add("open: chest row " + id + " gave nothing (" + reason + "), " + noAwardInARow + " in a row, "
					+ (room == 0 ? "every reward is full" : room == 1 ? "room for " + roomFor : "rewards unknown"));
				if (room == 0) {
					if (failure == "")
						failure = FULL_REWARDS;
				} else if (noAwardInARow >= NO_AWARD_LIMIT) {
					if (failure == "")
						failure = "nothing was awarded " + NO_AWARD_LIMIT + " times in a row (due to full inventory)";
				} else {
					queue.push(id);
				}
				sendNext = true;
				return;
			}
			if (isLost(reason) && failure == "") {
				retryLost(id, reason, !Chests.isItemBox(kind.gmId));
				return;
			}
			log.add("open: chest row " + id + " FAILED after " + ms + " ms: " + reason);
			if (failure == "")
				failure = reason;
			sendNext = true;
			return;
		}
		noAwardInARow = 0;
		lostInARow = 0;
		done++;
		dropped.push(id);
		removeRow(id);
		var got = "";
		try
			got = collect(details)
		catch (error:Dynamic) {
			got = "unreadable reply: " + Std.string(error);
			ErrorLog.report("Could not read what a chest gave", error);
		}
		log.add("open: chest row " + id + " opened (" + done + "/" + target + ", " + inFlight.length + " still waiting) in " + ms + " ms: " + got);
		showProgress();
		sendNext = true;
	}

	static function toNumber(value:Dynamic):Int {
		if (value == null)
			return 0;
		var n = Std.parseInt(Std.string(value));
		return n == null ? 0 : n;
	}

	/** Adds what one chest gave to the results (the same reading as the game's reveal) and describes it. */
	function collect(details:Dynamic):String {
		var f = facade();
		var source:Dynamic = details;
		if (source != null && Reflect.field(source, "OfferId") == null && Reflect.field(source, "customResult") != null) {
			var custom:Dynamic = Reflect.field(source, "customResult");
			source = Reflect.field(custom, "purchasedChestResults");
		}
		if (source == null)
			return "no details in the reply";
		var offerId = toNumber(Reflect.field(source, "OfferId"));
		var weaponId = toNumber(Reflect.field(source, "WeaponId"));
		var rawOffer:Dynamic = offerId > 0 ? f.gameMaster.offerById.itemFor(offerId) : null;
		var offer:GMOffer = Std.isOfType(rawOffer, GMOffer) ? rawOffer : null;
		if (offer == null) {
			var entry = new Loot();
			entry.weaponId = weaponId;
			loot.push(entry);
			var raw:Dynamic = ChestLog.inventory(f).items.itemFor(weaponId);
			var item:account.ItemInfo = Std.isOfType(raw, account.ItemInfo) ? raw : null;
			if (item == null) {
				unjudged.push(entry);
				return "weapon " + weaponId + " (not in the inventory yet)";
			}
			entry.item = item;
			var verdict = judge(entry, item);
			var mods:Array<String> = [];
			for (m in item.modifiers)
				if (m != null)
					mods.push(m.Constant);
			if (item.legendaryModifier > 0)
				mods.push("legendary " + item.legendaryModifier);
			var aesthetic = item.gmWeaponItem == null ? null : item.gmWeaponItem.getWeaponAesthetic(item.requiredLevel, item.legendaryModifier > 0);
			var name = aesthetic == null ? "weapon" : GameMasterLocale.getGameMasterSubString("WEAPON_AESTHETIC_NAME", aesthetic.Constant);
			var rarity = item.rarity == null ? "?" : Std.string(item.rarity.Constant);
			var parts = ["weapon", Std.string(weaponId), name, "level", Std.string(item.requiredLevel), rarity, "power", Std.string(item.power)];
			return parts.join(" ") + (mods.length == 0 ? "" : " [" + mods.join(", ") + "]") + " -> " + verdict;
		}
		var texts:Array<String> = [];
		// A bundle (for example "9 Booster Potions"): one tile per thing it gives, named without the batch size
		// ("Booster Potions") and counting everything gained (two of those bundles: x18).
		if (offer.IsBundle) {
			var id = bundleKey(offer);
			var stackId = bundleStackable(offer);
			var entry = findItem(id);
			if (entry == null) {
				entry = new Loot();
				entry.stackableId = id;
				entry.count = 0;
				var name = GameMasterLocale.getGameMasterSubString("BUNDLE_OFFER_NAME", Std.string(offer.Id));
				entry.name = withoutBatch(name == null || name == "" ? Std.string(offer.BundleName) : name);
				entry.description = offer.BundleDescription == null ? "" : Std.string(offer.BundleDescription);
				entry.iconSwf = offer.BundleSwfFilepath;
				entry.iconName = offer.BundleIcon;
				if (stackId > 0) {
					// The item's own description, without the bundle's "Nine potions!".
					var rawStack:Dynamic = f.gameMaster.stackableById.itemFor(stackId);
					var stack:GMStackable = Std.isOfType(rawStack, GMStackable) ? rawStack : null;
					if (stack != null) {
						entry.description = GameMasterLocale.getGameMasterSubString("STACKABLE_DESCRIPTION", stack.Constant);
						entry.extra = Locale.getString("EQUIP_LIMIT") + stack.EquipLimit;
					}
				}
				// Keys (the store's key tab, or a key picture) glow in their chest type's color.
				var icon = offer.BundleIcon == null ? "" : Std.string(offer.BundleIcon);
				if (offer.Tab == "KEY" || icon.indexOf("_keys_") >= 0)
					entry.glow = Chests.rarityColor(offer.Rarity == null ? "" : Std.string(offer.Rarity));
				loot.push(entry);
			}
			entry.count += bundleAmount(offer);
			return entry.name;
		}
		if (offer.Details != null)
			for (i in 0...offer.Details.length) {
				var detail = offer.Details[i];
				if (detail.StackableId != 0) {
					var rawStack:Dynamic = f.gameMaster.stackableById.itemFor(detail.StackableId);
					var stack:GMStackable = Std.isOfType(rawStack, GMStackable) ? rawStack : null;
					var id:Int = cast detail.StackableId;
					var entry = findItem(id);
					if (entry == null) {
						entry = new Loot();
						entry.stackableId = id;
						entry.count = 0;
						if (stack != null) {
							entry.name = GameMasterLocale.getGameMasterSubString("STACKABLE_NAME", stack.Constant);
							entry.description = GameMasterLocale.getGameMasterSubString("STACKABLE_DESCRIPTION", stack.Constant);
							entry.extra = Locale.getString("EQUIP_LIMIT") + stack.EquipLimit;
							entry.iconSwf = stack.UISwfFilepath;
							entry.iconName = stack.IconName;
						}
						loot.push(entry);
					}
					entry.count += detail.StackableCount == 0 ? 1 : (cast detail.StackableCount : Int);
					texts.push(entry.name == "" ? "item " + id : entry.name);
				} else if (detail.PetId != 0) {
					var rawPet:Dynamic = f.gameMaster.npcById.itemFor(detail.PetId);
					var pet:GMNpc = Std.isOfType(rawPet, GMNpc) ? rawPet : null;
					var entry = new Loot();
					// Each pet its own tile, never merged with items or bundles.
					entry.stackableId = -1000000 - (cast detail.PetId : Int) - loot.length;
					if (pet != null) {
						entry.name = GameMasterLocale.getGameMasterSubString("PET_NAME", pet.Constant);
						entry.iconSwf = pet.IconSwfFilepath;
						entry.iconName = pet.IconName;
					}
					loot.push(entry);
					texts.push("pet " + entry.name);
				}
			}
		return texts.length == 0 ? "offer " + offerId : texts.join(", ");
	}

	/** Reads the run's hero settings once at the start. */
	function prepareKeep(f:DBFacade):Void {
		keepAccount = Std.string(f.dbAccountInfo.id);
		keepHero = heroInfo == null || heroInfo.gmHero == null ? "" : Std.string(heroInfo.gmHero.Constant);
		keepNames = [];
		keepConstants = [];
		sellIds = [];
		sellSince = [];
		soldCount = 0;
		soldCoins = 0;
		sellFailed = 0;
		unjudged = [];
		if (keepSettings == null || heroInfo == null)
			return;
		for (w in KeepEditor.weaponsFor(f, heroInfo)) {
			keepNames.push(Std.string(w.Name));
			keepConstants.push(Std.string(w.Constant));
		}
	}

	/** Keeps or sells a weapon from the run, by the hero's auto keep / sell settings for its type. */
	function judge(entry:Loot, item:account.ItemInfo):String {
		if (keepSettings == null || keepHero == "" || item.gmWeaponItem == null)
			return "kept (no settings)";
		var at = keepNames.indexOf(Std.string(item.gmWeaponItem.Name));
		if (at < 0)
			return "kept (not a weapon type of this hero)";
		var keys = ModifierList.keysOf(facade(), item);
		var verdict = keepSettings.decide(keepAccount, keepHero, keepConstants[at], keys);
		var why = keepSettings.reason;
		if (verdict != KeepRule.SELL) {
			// A wanted weapon (kept for its preferred modifiers, not by a keep all plan) ends the run when the
			// account's "Stop when receiving a wanted weapon?" is YES.
			if (keepSettings.wanted == 1 && keepSettings.stopOnWanted(keepAccount) == "yes") {
				stopRun("you received a wanted weapon");
				return "kept, WANTED (" + why + "); stopping";
			}
			return "kept (" + why + ")";
		}
		if (item.isEquipped)
			return "kept (equipped)";
		sell(entry, item);
		return "selling (" + why + ")";
	}

	function sell(entry:Loot, item:account.ItemInfo):Void {
		var id:Int = cast item.databaseId;
		var coins = item.sellCoins;
		sellIds.push(id);
		sellSince.push(haxe.Timer.stamp());
		try {
			account.StoreServices.sellWeapon(facade(), item.databaseId, function(_:Dynamic) {
				var at = sellIds.indexOf(id);
				if (at < 0)
					return;
				sellIds.splice(at, 1);
				sellSince.splice(at, 1);
				entry.sold = 1;
				soldCount++;
				soldCoins = soldCoins + coins;
				log.add("sell: weapon " + id + " sold for " + coins + " coins (" + Std.int(facade().dbAccountInfo.basicCurrency) + " coins now)");
				sendNext = true;
			}, function(error:Dynamic) {
				var at = sellIds.indexOf(id);
				if (at < 0)
					return;
				sellIds.splice(at, 1);
				sellSince.splice(at, 1);
				sellFailed++;
				log.add("sell: weapon " + id + " NOT sold, kept: " + Std.string(error));
				sendNext = true;
			});
		} catch (error:Dynamic) {
			var at = sellIds.indexOf(id);
			if (at >= 0) {
				sellIds.splice(at, 1);
				sellSince.splice(at, 1);
			}
			sellFailed++;
			log.add("sell: weapon " + id + " could not be sent, kept: " + Std.string(error));
		}
	}

	/** Weapons whose data arrived after their chest's reply: judged once the inventory has them. */
	function judgeWaiting(last:Bool):Void {
		if (unjudged.length == 0)
			return;
		var inv = ChestLog.inventory(facade());
		var left:Array<Loot> = [];
		for (entry in unjudged) {
			var raw:Dynamic = inv == null ? null : inv.items.itemFor(entry.weaponId);
			var item:account.ItemInfo = Std.isOfType(raw, account.ItemInfo) ? raw : null;
			if (item == null || item.gmWeaponItem == null) {
				if (last)
					log.add("open: weapon " + entry.weaponId + " never showed up in the inventory; kept");
				else
					left.push(entry);
				continue;
			}
			entry.item = item;
			log.add("open: weapon " + entry.weaponId + " " + Std.string(item.gmWeaponItem.Name) + " arrived -> " + judge(entry, item));
		}
		unjudged = left;
	}

	/** Keys first, then gems, the other items, the kept weapons and the sold weapons; each group in opening order. */
	function resultOrder():Array<Loot> {
		var keys:Array<Loot> = [];
		var gems:Array<Loot> = [];
		var items:Array<Loot> = [];
		var kept:Array<Loot> = [];
		var sold:Array<Loot> = [];
		for (entry in loot) {
			if (entry.isWeapon() && entry.sold == 1)
				sold.push(entry);
			else if (entry.isWeapon())
				kept.push(entry);
			else if (entry.isKey())
				keys.push(entry);
			else if (entry.isGem())
				gems.push(entry);
			else
				items.push(entry);
		}
		return keys.concat(gems).concat(items).concat(kept).concat(sold);
	}

	function findItem(stackableId:Int):Loot {
		for (entry in loot)
			if (entry.stackableId == stackableId)
				return entry;
		return null;
	}

	/** The power-up a bundle gives, when it gives only one kind of power-up; 0 otherwise. */
	static function bundleStackable(offer:GMOffer):Int {
		if (offer.Details == null || offer.Details.length == 0)
			return 0;
		var id:Int = cast offer.Details[0].StackableId;
		for (i in 0...offer.Details.length)
			if ((cast offer.Details[i].StackableId : Int) != id)
				return 0;
		return id;
	}

	/**
	 * The tile a bundle's rewards go to: the same for every batch size of one thing ("2 Booster Potions" and
	 * "9 Booster Potions", "5 Gems" and "50 Gems"), so they add up. Negative, apart from inventory power-up ids.
	 */
	static function bundleKey(offer:GMOffer):Int {
		var stackId = bundleStackable(offer);
		if (stackId > 0)
			return -(10000000 + stackId);
		if (offer.Details != null && offer.Details.length == 1) {
			var d = offer.Details[0];
			if (d.Gems > 0)
				return -20000001;
			if (d.Coins > 0)
				return -20000002;
			if (d.WeaponSlots > 0)
				return -20000003;
			if (d.BasicKeys > 0)
				return -20000011;
			if (d.UncommonKeys > 0)
				return -20000012;
			if (d.RareKeys > 0)
				return -20000013;
			if (d.LegendaryKeys > 0)
				return -20000014;
		}
		return -(cast offer.Id : Int);
	}

	/** How much one bundle gives in all ("9 Booster Potions": 9, "50 Gems": 50); 1 when it has no single amount. */
	static function bundleAmount(offer:GMOffer):Int {
		if (offer.Details == null || offer.Details.length == 0)
			return 1;
		if (bundleStackable(offer) > 0) {
			var total = 0;
			for (i in 0...offer.Details.length)
				total += offer.Details[i].StackableCount == 0 ? 1 : (cast offer.Details[i].StackableCount : Int);
			return total;
		}
		if (offer.Details.length != 1)
			return 1;
		var d = offer.Details[0];
		var amount:Int = cast(d.Gems + d.Coins + d.WeaponSlots + d.BasicKeys + d.UncommonKeys + d.RareKeys + d.LegendaryKeys);
		return amount > 0 ? amount : 1;
	}

	/** A bundle's name without its batch size: "9 Booster Potions" -> "Booster Potions", "1 Rare Key" -> "Rare Key". */
	static function withoutBatch(name:String):String {
		if (name == null)
			return "";
		var i = 0;
		while (i < name.length && name.charCodeAt(i) >= 48 && name.charCodeAt(i) <= 57)
			i++;
		if (i == 0 || i >= name.length || name.charAt(i) != " ")
			return name;
		var rest = StringTools.trim(name.substr(i));
		return rest == "" ? name : rest;
	}

	function openResults(f:DBFacade, chest:ChestKind, count:Int, reason:String, got:Array<Loot>, retries:Int, sold:Int, coins:Int):Void {
		resultsPopup = show(Popup.one(f, "CHEST_HUNTER_OPENED", "OK", function() closeResults(), function(p:Popup) {
			p.setTitle("Open", Look.GREEN, " more");
			var size = p.messageSize();
			var headerHeight = size * 1.6 + (reason != "" ? size * 1.5 : 0) + (retries > 0 ? size * 1.0 : 0) + (sold > 0 ? size * 1.0 : 0);
			var padding = size * 0.8;
			results = new Results(f);
			var ready = results.prepare(inventory());
			// Wide enough for 6 tiles a row, then as tall as the rows need (up to the screen); beyond that it scrolls.
			if (ready && got.length > 0)
				p.widen(results.neededWidth(6));
			var width = p.inside().width;
			var gridHeight = ready ? results.gridHeight(got.length, width) : 0;
			var area = p.fit(headerHeight + padding + gridHeight + 2, true);
			var wide = p.inside();
			var header:Array<Segment> = [new Segment(count > 0 ? "Opened" : "No chests were opened", p.messageColor(), p.messageFilters())];
			if (count > 0)
				for (s in amountSegments(chest, count, p, ""))
					header.push(s);
			Look.richText(p.art, header, new Rectangle(area.x, area.y, area.width, size * 1.4), size);
			var top = area.y + size * 1.6;
			// Boxes opened again because their reward was already at the stack limit: a smaller row under it.
			if (retries > 0) {
				var note = [
					new Segment("(" + retries + (retries == 1 ? " retry" : " retries") + " due to max stack rule)", p.messageColor(), p.messageFilters())
				];
				Look.richText(p.art, note, new Rectangle(area.x, top - size * 0.2, area.width, size * 1.1), size * 0.7);
				top = top + size * 1.0;
			}
			// Weapons the auto keep / sell settings sold, and the coins they gave.
			if (sold > 0) {
				var soldNote = [
					new Segment("(" + sold + (sold == 1 ? " weapon" : " weapons") + " auto sold for ", p.messageColor(), p.messageFilters()),
					new Segment(Look.thousands(coins) + " coins", Look.YELLOW, p.messageFilters()),
					new Segment(")", p.messageColor(), p.messageFilters())
				];
				Look.richText(p.art, soldNote, new Rectangle(area.x, top - size * 0.2, area.width, size * 1.1), size * 0.7);
				top = top + size * 1.0;
			}
			if (reason != "") {
				var why = [new Segment("Stopped: " + reason, 0xFF6A5A, p.messageFilters())];
				Look.richText(p.art, why, new Rectangle(area.x, top, area.width, size * 1.3), size * 0.85);
				top = top + size * 1.5;
			}
			top = top + padding;
			if (ready)
				results.build(p.art, new Rectangle(wide.x, top, wide.width, Math.max(Results.TILE, area.bottom - top)), got);
		}));
	}

	function closeResults():Void {
		if (results != null)
			results.dispose();
		results = null;
		resultsPopup = null;
	}

	// ---- Abandon more ----

	/** fromPopup: opened again from the confirmation's CANCEL, while that popup is still closing. */
	public function abandonMore(chest:ChestKind, start:Int = 1, fromPopup:Bool = false):Void {
		if (busy || (!fromPopup && active()))
			return;
		var f = facade();
		var available = Chests.count(f, chest.gmId);
		log.add("abandon more opened for " + chest.name + ": " + available + " available | " + ChestLog.describe(f));
		if (available <= 0)
			return;
		kind = chest;
		opening = false;
		storageFull = false;
		owned = available;
		max = available;
		limitReason = "You don't have more of this type of " + (Chests.isItemBox(chest.gmId) ? "item box" : "weapon chest");
		value = clamp(start);
		picker = show(Popup.two(f, "CHEST_HUNTER_ABANDON", "ABANDON " + value, function() confirm(), "CANCEL", function() closePicker(), buildPicker));
	}

	function clamp(v:Int):Int {
		return v < 1 ? 1 : (v > max ? max : v);
	}

	function buildPicker(p:Popup):Void {
		var f = facade();
		p.setTitle(opening ? "Open" : "Abandon", opening ? Look.GREEN : Look.RED, " more");
		p.swapButtons();
		abandonButton = p.left;
		var area = p.contentArea();
		// The chest picture with the number owned, then the number picker under it.
		var row = Math.min(52, area.height * 0.24);
		// Weapon chests open for a hero (their weapons fit that hero), so the picker shows which one. The popup
		// gets taller for that row, so the chest keeps its full size.
		var showHero = opening && !Chests.isItemBox(kind.gmId);
		var heroHeight = showHero ? row * 0.95 : 0;
		// Weapon chests also get the full-width "auto keep / sell settings" row under the number row.
		var settingsHeight = showHero ? row * 0.8 : 0;
		var tileSize = 118.;
		if (showHero) {
			tileSize = 130;
			// Number row, settings row and OPEN row close together: the gap above OPEN is 1.2 times the one above
			// the settings button (the frame already keeps 12 under the content).
			var g = row * 0.8 * 0.3;
			area = p.fit(4 + tileSize + 10 + heroHeight + 12 + row * 0.8 + g + settingsHeight + Math.max(0, g * 1.2 - 12), true);
		} else {
			tileSize = Math.max(48, Math.min(area.height - row - 30, 118));
		}
		var tileRect = new Rectangle(area.x + (area.width - tileSize) / 2, area.y + 4, tileSize, tileSize);
		tile(p.art, tileRect, f);
		var under = tileRect.bottom;
		if (showHero) {
			heroRow(p.art, new Rectangle(area.x, tileRect.bottom + 10, area.width, heroHeight), f);
			under = tileRect.bottom + 10 + heroHeight;
		}
		// Every row spans the same box as the OPEN and CANCEL buttons below, edge to edge.
		var box = new Rectangle(area.x, 0, area.width, 0);
		if (p.left != null && p.right != null && p.left.root != null && p.right.root != null) {
			var both = p.left.root.getBounds(p.art).union(p.right.root.getBounds(p.art));
			box = new Rectangle(both.x, 0, both.width, 0);
		}
		var gap = row * 0.22;
		// The number sits close between - and +; RESET and MAX take the rest of the width.
		var numberWidth = row * 1.7;
		var wide = (box.width - row * 2 - numberWidth - gap * 4) / 2;
		if (wide < row * 1.6) {
			wide = row * 1.6;
			numberWidth = Math.max(row * 1.2, box.width - row * 2 - wide * 2 - gap * 4);
		}
		var y = showHero ? under + 14 : under + Math.max(10, (area.bottom - under - row) / 2);
		if (storageFull) {
			var message = [new Segment("Weapon storage is full", 0xFF6A5A, p.messageFilters())];
			Look.richText(p.art, message, new Rectangle(area.x, y - row * 0.2, area.width, row * 1.4), row * 0.6);
			if (p.left != null) {
				p.left.enabled = false;
				p.left.root.alpha = 0.45;
			}
			Popup.setButtonText(abandonButton, "OPEN");
			return;
		}
		// One height and one text size for the whole row, the same as the settings button under it: the - and +
		// stay square, RESET and MAX keep their width, the number takes the rest.
		var h = row * 0.8;
		var text = h * 0.42;
		var top = y + (row - h) / 2;
		// - and + and the number: the same text size as the OPEN button (RESET and MAX stay smaller).
		var big = h * 0.6;
		try {
			var openLabel = p.left == null ? null : p.left.label;
			if (openLabel != null && openLabel.defaultTextFormat.size != null && openLabel.height > 0)
				big = cast(openLabel.defaultTextFormat.size, Float) * openLabel.getBounds(p.art).height / openLabel.height;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not read the OPEN button's text size", error);
		}
		var gapAbove = h * 0.3;
		var settingsTop = top + h + gapAbove;
		if (showHero && p.left != null && p.left.root != null) {
			// Anchored on the OPEN row: settings 1.2 gaps above it, the number row one gap above the settings.
			settingsTop = p.left.root.getBounds(p.art).y - gapAbove * 1.2 - settingsHeight;
			top = settingsTop - gapAbove - h;
		}
		numberWidth = box.width - wide * 2 - h * 2 - gap * 4;
		var x = box.x;
		var reset = Look.button(f, p.art, "RESET", new Rectangle(x, top, wide, h), function() setValue(1), text);
		x = x + wide + gap;
		var minus = Look.button(f, p.art, "-", new Rectangle(x, top, h, h), function() setValue(value - 1), big);
		x = x + h + gap;
		numberRect = new Rectangle(x, top, numberWidth, h);
		number = Look.numberField(p.art, numberRect, big);
		x = x + numberWidth + gap;
		// + and MAX are drawn by limitButtons (grey at the limit).
		plusRect = new Rectangle(x, top, h, h);
		maxRect = new Rectangle(box.right - wide, top, wide, h);
		bigText = big;
		smallText = text;
		atLimit = -1;
		var settings:UIButton = null;
		if (showHero) {
			var settingsRect = new Rectangle(box.x, settingsTop, box.width, settingsHeight);
			settings = Look.button(f, p.art, "Edit auto keep / sell settings", settingsRect, function() openSettings(), text);
		}
		resetButton = reset;
		minusButton = minus;
		settingsButton = settings;
		pickerButtons = [reset, minus];
		if (settings != null)
			pickerButtons.push(settings);
		limitButtons(p);
		number.addEventListener(Event.CHANGE, typed);
		number.addEventListener(FocusEvent.FOCUS_OUT, function(_) setValue(value));
		number.addEventListener(KeyboardEvent.KEY_DOWN, function(e:KeyboardEvent) {
			if (e.keyCode == 13 && number.stage != null)
				number.stage.focus = null;
		});
		setValue(value);
		link(p, reset, minus, plusButton, maxButton, settings);
	}

	/** + and MAX: green, or grey when the number is at the limit (pressing them then says why). */
	function limitButtons(p:Popup):Void {
		if (p == null || plusRect == null || maxRect == null)
			return;
		var at = value >= max ? 1 : 0;
		if (at == atLimit)
			return;
		atLimit = at;
		for (old in [plusButton, maxButton])
			if (old != null) {
				pickerButtons.remove(old);
				if (old.root != null && old.root.parent != null)
					old.root.parent.removeChild(old.root);
				old.destroy();
			}
		var palette = at == 1 ? Look.GREY_BUTTON : Look.GREEN_BUTTON;
		var f = facade();
		plusButton = Look.button(f, p.art, "+", plusRect, function() {
			if (value >= max)
				showLimit();
			else
				setValue(value + 1);
		}, bigText, null, palette);
		maxButton = Look.button(f, p.art, "MAX", maxRect, function() {
			if (value >= max)
				showLimit();
			else
				setValue(max);
		}, smallText, null, palette);
		pickerButtons.push(plusButton);
		pickerButtons.push(maxButton);
		if (resetButton != null && minusButton != null)
			link(p, resetButton, minusButton, plusButton, maxButton, settingsButton);
	}

	/** Why the number cannot go higher, over the picker for 5 seconds. */
	function showLimit():Void {
		if (picker == null || !picker.open() || numberRect == null)
			return;
		var inside = picker.inside();
		limitNote = Note.show(picker.art, inside.x + inside.width / 2, numberRect.y - 8, Math.min(560, inside.width * 0.96), limitReason,
			picker.messageFilters(), 5, limitNote);
		log.add("picker: at the limit of " + max + " (" + limitReason + ")");
	}

	/** Keyboard edits: digits only, never above the number owned; an empty field waits for more typing. */
	function typed(_:Event):Void {
		var text = number.text;
		recenter();
		if (text == "")
			return;
		var v = Std.parseInt(text);
		if (v == null)
			v = 1;
		if (v > max) {
			v = max;
			number.text = Std.string(v);
			recenter();
			showLimit();
		}
		value = v < 1 ? 1 : v;
		Popup.setButtonText(abandonButton, verb() + value);
		limitButtons(picker);
	}

	function recenter():Void {
		if (number == null || numberRect == null)
			return;
		Look.center(number, numberRect);
		number.scrollH = 0;
	}

	function setValue(v:Int):Void {
		value = clamp(v);
		if (number != null) {
			number.text = Std.string(value);
			recenter();
		}
		Popup.setButtonText(abandonButton, verb() + value);
		limitButtons(picker);
	}

	/** Controller: the picker row sits above the native ABANDON (left) and CANCEL (right) buttons. */
	function link(p:Popup, reset:UIButton, minus:UIButton, plus:UIButton, maxButton:UIButton, ?settings:UIButton):Void {
		try {
			// The picker links again when + and MAX are redrawn: the game refuses a second target for the same
			// direction, so each link is cleared before it is set.
			var row = [reset, minus, plus, maxButton];
			for (i in 0...row.length) {
				if (i > 0) {
					row[i].clearLeftNavigation();
					row[i].leftNavigation = row[i - 1];
				}
				if (i < row.length - 1) {
					row[i].clearRightNavigation();
					row[i].rightNavigation = row[i + 1];
				}
				var below = settings != null ? settings : (i < 2 ? p.left : p.right);
				if (below != null) {
					row[i].clearDownNavigation();
					row[i].downNavigation = below;
				}
			}
			if (settings != null) {
				settings.clearUpNavigation();
				settings.upNavigation = minus;
				if (p.left != null) {
					settings.clearDownNavigation();
					settings.downNavigation = p.left;
				}
			}
			if (p.left != null) {
				p.left.clearUpNavigation();
				p.left.upNavigation = settings != null ? settings : minus;
			}
			if (p.right != null) {
				p.right.clearUpNavigation();
				p.right.upNavigation = settings != null ? settings : plus;
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not link the picker buttons for the controller", error);
		}
	}

	/**
	 * The chest picture exactly like its inventory tile: a copy of the grid slot's wooden frame, the game's
	 * own "inv_slot" item (same icon size and the same yellow "xN" count) and the chest's colored background.
	 * Falls back to a plain drawn frame when the inventory art is not available.
	 */
	function tile(parent:Sprite, rect:Rectangle, f:DBFacade):Void {
		if (loader != null)
			loader.destroy();
		loader = new AssetLoadingComponent(f);
		try {
			if (nativeTile(parent, rect))
				return;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not copy the inventory tile", error);
		}
		drawnTile(parent, rect);
	}

	function nativeTile(parent:Sprite, rect:Rectangle):Bool {
		var inv:Dynamic = inventory();
		if (inv == null)
			return false;
		var swf:SwfAsset = cast Reflect.field(inv, "mSwfAsset");
		var grid:Dynamic = Reflect.field(inv, "mInventoryGridElements");
		var slot:MovieClip = grid == null ? null : cast grid[0];
		if (swf == null || slot == null)
			return false;
		var item:MovieClip = cast swf.instantiateRuntimeSymbol("inv_slot", []);
		if (item == null)
			return false;
		// Only the slot's own frame art, measured on its painted pixels (the same on every inventory tab).
		var picture = Frame.copy(slot);
		if (picture == null)
			return false;
		var whole = Frame.bounds(slot);
		var b = Frame.painted(slot, picture);
		var frame = new openfl.display.Bitmap(picture);
		frame.smoothing = true;
		frame.scaleX = frame.scaleY = 1 / Frame.SCALE;
		frame.x = whole.x;
		frame.y = whole.y;
		var holder = new Sprite();
		holder.mouseEnabled = false;
		holder.mouseChildren = false;
		holder.addChild(frame);
		holder.addChild(item);
		item.stop();
		// The red "cannot use" overlays (unequippable, unusable) are only for weapons; they would cover the chest.
		for (name in ["new_label", "selected_effect", "unequippable", "unusable"]) {
			var extra = item.getChildByName(name);
			if (extra != null)
				extra.visible = false;
		}
		var label:TextField = cast item.getChildByName("number_label");
		if (label != null) {
			brain.utils.TextUtil.setText(label, "x" + owned);
			label.visible = true;
		}
		var icon:MovieClip = cast item.getChildByName("icon");
		if (icon != null) {
			while (icon.numChildren > 0)
				icon.removeChildAt(0);
			// The background stays below the chest, whichever loads first.
			var back = new Sprite();
			var front = new Sprite();
			icon.addChild(back);
			icon.addChild(front);
			var owner = loader;
			var art = kind;
			if (art.hasBackground && art.backgroundSwf != null && art.backgroundSwf != "") {
				loader.getSwfAsset(DBFacade.buildFullDownloadPath(art.backgroundSwf), function(asset:SwfAsset) {
					if (owner != loader)
						return;
					var clip:MovieClip = cast asset.instantiateRuntimeSymbol(art.backgroundName, []);
					if (clip != null)
						back.addChild(clip);
				});
			}
			if (art.uiSwf != "") {
				loader.getSwfAsset(DBFacade.buildFullDownloadPath(art.uiSwf), function(asset:SwfAsset) {
					if (owner != loader)
						return;
					var clip:MovieClip = cast asset.instantiateRuntimeSymbol(art.uiIcon, []);
					if (clip == null)
						return;
					var size = art.iconScale > 0 ? art.iconScale : 72;
					clip.scaleX = clip.scaleY = 72 / size;
					front.addChild(clip);
				});
			}
		}
		parent.addChild(holder);
		var scale = Math.min(rect.width / b.width, rect.height / b.height);
		holder.scaleX = holder.scaleY = scale;
		holder.x = rect.x + (rect.width - b.width * scale) / 2 - b.x * scale;
		holder.y = rect.y + (rect.height - b.height * scale) / 2 - b.y * scale;
		return true;
	}

	function drawnTile(parent:Sprite, rect:Rectangle):Void {
		var box = new Sprite();
		box.x = rect.x;
		box.y = rect.y;
		box.mouseEnabled = false;
		box.mouseChildren = false;
		parent.addChild(box);
		var g = box.graphics;
		g.lineStyle(4, 0x2A1505);
		g.beginFill(0x6B3B16);
		g.drawRoundRect(0, 0, rect.width, rect.height, 12, 12);
		g.endFill();
		var inner = new Rectangle(6, 6, rect.width - 12, rect.height - 12);
		var back = new Sprite();
		var front = new Sprite();
		box.addChild(back);
		box.addChild(front);
		var count = new TextField();
		count.defaultTextFormat = new openfl.text.TextFormat(Look.font, Std.int(rect.height * 0.24), 0xFFD21F, true);
		count.embedFonts = Look.embedded;
		count.autoSize = "left";
		count.selectable = false;
		count.mouseEnabled = false;
		count.text = "x" + owned;
		count.filters = [new openfl.filters.GlowFilter(0x000000, 1, 3, 3, 10, 1)];
		count.x = (rect.width - count.width) / 2;
		count.y = rect.height - count.height * 0.8;
		box.addChild(count);
		var owner = loader;
		var art = kind;
		if (art.hasBackground && art.backgroundSwf != null && art.backgroundSwf != "") {
			loader.getSwfAsset(DBFacade.buildFullDownloadPath(art.backgroundSwf), function(asset:SwfAsset) {
				if (owner != loader)
					return;
				place(asset, art.backgroundName, back, inner, 1);
			});
		}
		if (art.iconSwf != "") {
			loader.getSwfAsset(DBFacade.buildFullDownloadPath(art.iconSwf), function(asset:SwfAsset) {
				if (owner != loader)
					return;
				place(asset, art.iconName, front, inner, 0.86);
			});
		}
	}

	/** "HERO SELECTED :" and the hero's portrait in a rounded yellow frame, centered in the rectangle. */
	function heroRow(parent:Sprite, rect:Rectangle, f:DBFacade):Void {
		if (!resolveHero())
			return;
		var avatar = heroInfo;
		var label = new openfl.text.TextField();
		var size = Std.int(rect.height * 0.34);
		label.defaultTextFormat = new openfl.text.TextFormat(Look.font, size, 0xFFFFFF, true);
		label.embedFonts = Look.embedded;
		label.autoSize = "none";
		label.wordWrap = false;
		label.multiline = false;
		label.selectable = false;
		label.mouseEnabled = false;
		label.width = 600;
		label.text = "HERO SELECTED :";
		// Sized to the measured text plus room for the font's wide letters, so nothing is cut off.
		label.width = label.textWidth + size * 0.6 + 8;
		label.height = label.textHeight + size * 0.3 + 6;
		label.filters = [Look.outline()];
		var side = rect.height;
		var gap = side * 0.3;
		var total = label.width + gap + side;
		label.x = rect.x + (rect.width - total) / 2;
		label.y = rect.y + (rect.height - label.height) / 2;
		parent.addChild(label);
		var box = new Sprite();
		box.x = label.x + label.width + gap;
		box.y = rect.y;
		box.mouseEnabled = false;
		box.mouseChildren = false;
		parent.addChild(box);
		var portrait = new Sprite();
		box.addChild(portrait);
		// Rounded corners: the portrait is masked, then the yellow frame is drawn over its edge.
		var corner = side * 0.22;
		var mask = new Sprite();
		mask.graphics.beginFill(0xFFFFFF);
		mask.graphics.drawRoundRect(0, 0, side, side, corner, corner);
		mask.graphics.endFill();
		box.addChild(mask);
		portrait.mask = mask;
		var border = new Sprite();
		var line = Math.max(1.5, side * 0.06);
		border.graphics.lineStyle(line, Look.YELLOW);
		border.graphics.drawRoundRect(line / 2, line / 2, side - line, side - line, corner, corner);
		box.addChild(border);
		var skin:gameMasterDictionary.GMSkin = avatar == null ? null : f.gameMaster.getSkinByType(avatar.skinId);
		if (skin == null || loader == null)
			return;
		var owner = loader;
		var art = new Rectangle(0, 0, side, side);
		loader.getSwfAsset(DBFacade.buildFullDownloadPath(skin.IconSwfFilepath), function(asset:SwfAsset) {
			if (owner != loader)
				return;
			try {
				var clip:MovieClip = cast asset.instantiateRuntimeSymbol(skin.IconName, []);
				if (clip == null)
					return;
				clip.stop();
				portrait.addChild(clip);
				// Fill the frame like the chest card's portrait does.
				clip.scaleX = clip.scaleY = 1;
				var b = clip.getBounds(clip);
				if (b.width <= 0 || b.height <= 0)
					return;
				var scale = Math.max(art.width / b.width, art.height / b.height);
				clip.scaleX = clip.scaleY = scale;
				clip.x = (art.width - b.width * scale) / 2 - b.x * scale;
				clip.y = (art.height - b.height * scale) / 2 - b.y * scale;
			} catch (error:Dynamic) {
				ErrorLog.report("Could not draw the hero portrait", error);
			}
		});
	}

	function place(asset:SwfAsset, symbol:String, host:Sprite, rect:Rectangle, share:Float):Void {
		try {
			var clip:MovieClip = cast asset.instantiateRuntimeSymbol(symbol, []);
			if (clip == null)
				return;
			clip.stop();
			host.addChild(clip);
			fit(clip, rect, share);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not draw the chest picture", error);
		}
	}

	static function fit(node:DisplayObject, rect:Rectangle, share:Float):Void {
		node.scaleX = node.scaleY = 1;
		var b = node.getBounds(node);
		if (b.width <= 0 || b.height <= 0)
			return;
		var scale = Math.min(rect.width / b.width, rect.height / b.height) * share;
		node.scaleX = node.scaleY = scale;
		node.x = rect.x + (rect.width - b.width * scale) / 2 - b.x * scale;
		node.y = rect.y + (rect.height - b.height * scale) / 2 - b.y * scale;
	}

	function closePicker():Void {
		clearPicker();
	}

	function clearPicker():Void {
		picker = null;
		for (b in pickerButtons)
			b.destroy();
		pickerButtons = [];
		plusButton = null;
		maxButton = null;
		resetButton = null;
		minusButton = null;
		settingsButton = null;
		plusRect = null;
		maxRect = null;
		limitNote = null;
		number = null;
		abandonButton = null;
		if (loader != null)
			loader.destroy();
		loader = null;
	}

	function kindFilters(chest:ChestKind, p:Popup):Array<BitmapFilter> {
		var list = p.messageFilters().copy();
		if (chest.glow >= 0)
			list.push(new openfl.filters.GlowFilter(chest.glow, 1, 7, 7, 2.2, 2));
		return list;
	}

	/** "10 Common chests" or "10 Royal Item Boxes", the type in its color. */
	function amountSegments(chest:ChestKind, n:Int, p:Popup, after:String):Array<Segment> {
		var normal = p.messageColor();
		var filters = p.messageFilters();
		var list:Array<Segment> = [new Segment(" " + n + " ", normal, filters)];
		if (chest.isChest) {
			list.push(new Segment(chest.name, chest.color, kindFilters(chest, p)));
			list.push(new Segment((n == 1 ? " chest" : " chests") + after, normal, filters));
		} else {
			list.push(new Segment(n == 1 ? chest.name : chest.plural, chest.color, kindFilters(chest, p)));
			list.push(new Segment(after, normal, filters));
		}
		return list;
	}

	/** Stacks rows of text in the popup's message area, centered; the row at index big is larger. */
	function rows(p:Popup, list:Array<Array<Segment>>, big:Int, short:Bool = false):Void {
		var size = p.messageSize();
		var gap = size * 0.7;
		var sizes:Array<Float> = [];
		var total = 0.0;
		for (i in 0...list.length) {
			var rowSize = i == big ? size * 1.35 : size;
			sizes.push(rowSize);
			total = total + rowSize * 1.3 + (i > 0 ? gap : 0);
		}
		// Short messages get a shorter popup with a little space above and below the text.
		var area = short ? p.compact(total + size * 1.2) : p.contentArea();
		var y = area.y + Math.max(0, (area.height - total) / 2);
		for (i in 0...list.length) {
			var h = sizes[i] * 1.3;
			Look.richText(p.art, list[i], new Rectangle(area.x, y, area.width, h), sizes[i]);
			y = y + h + gap;
		}
	}

	function confirm():Void {
		var chosen = value;
		var chest = kind;
		clearPicker();
		var f = facade();
		show(Popup.two(f, "CHEST_HUNTER_CONFIRM", "CONFIRM", function() start(chest, chosen), "CANCEL", function() abandonMore(chest, chosen, true),
			function(p:Popup) {
				p.setTitle("Abandon", Look.RED, " more");
				p.swapButtons();
				var glowing = p.messageFilters().copy();
				glowing.push(Look.yellowGlow(p.title == null ? Look.YELLOW : p.title.textColor));
				// Three rows: the question, the amount on its own row (bigger, with space around it), PROCEED?
				var first:Array<Segment> = [
					new Segment("You're going to ", p.messageColor(), p.messageFilters()),
					new Segment("Abandon", Look.RED, glowing)
				];
				var last:Array<Segment> = [new Segment("Proceed?", p.messageColor(), p.messageFilters())];
				rows(p, [first, amountSegments(chest, chosen, p, ""), last], 1);
			}));
	}

	// ---- The abandon run ----

	function start(chest:ChestKind, n:Int):Void {
		startRun(chest, n, false);
	}

	/** The inventory whose replies go through this run, and the facade whose refresh event is held back. */
	var replyInventory:account.DBInventoryInfo;

	var heldFacade:DBFacade;

	/**
	 * Every reply carries the whole account, and the game then refreshes the inventory screen, its side panels and
	 * more, and asks the server for the map scores: for one chest fine, for hundreds it brings the frame rate down.
	 * During a run the account data is still read from every reply, but the screens refresh once, at the end.
	 */
	function holdRefreshes(f:DBFacade):Void {
		var inv = ChestLog.inventory(f);
		if (inv != null && inv != replyInventory) {
			try {
				var original:Dynamic = Reflect.field(inv, "mResponseCallback");
				if (original != null) {
					var self = this;
					// Heroes read from a reply keep this callback too, so outside a run it does what the game's does.
					Reflect.setField(inv, "mResponseCallback", function(details:Dynamic) {
						if (self.busy)
							f.dbAccountInfo.parseResponse(details, false);
						else
							Reflect.callMethod(null, original, [details]);
					});
					replyInventory = inv;
				}
			} catch (error:Dynamic) {
				ErrorLog.report("Could not hold back the inventory refreshes", error);
			}
		}
		if (heldFacade == null && f != null) {
			heldFacade = f;
			// Sales answer through the store, with the game's refresh event: stopped before any screen gets it.
			f.eventManager.addEventListener(REFRESH_EVENT, holdEvent, false, 100000);
		}
	}

	function holdEvent(event:openfl.events.Event):Void {
		if (busy)
			event.stopImmediatePropagation();
	}

	/** The one refresh of every screen, for all the replies of the run. */
	function releaseRefreshes(refresh:Bool):Void {
		var f = heldFacade;
		heldFacade = null;
		if (f == null)
			return;
		f.eventManager.removeEventListener(REFRESH_EVENT, holdEvent);
		if (!refresh || f.dbAccountInfo == null)
			return;
		try
			f.eventManager.dispatchEvent(new events.DBAccountResponseEvent(f.dbAccountInfo))
		catch (error:Dynamic)
			ErrorLog.report("Could not refresh the screens after a run", error);
	}

	function startRun(chest:ChestKind, n:Int, open:Bool):Void {
		var f = facade();
		var ids = Chests.ids(f, chest.gmId);
		kind = chest;
		runOpen = open;
		loot = [];
		target = n < ids.length ? n : ids.length;
		if (open && !resolveHero()) {
			log.add("open: no hero selected; nothing opened");
			target = 0;
		}
		prepareKeep(f);
		queue = ids.slice(0, target);
		keysAtStart = Chests.keys(f, chest.gmId);
		opensSent = 0;
		buysPending = 0;
		keysBought = 0;
		coinsSpent = 0;
		keyOfferId = Chests.keyOfferId(f, chest.gmId);
		keyPrice = Chests.keyPrice(f, chest.gmId);
		chargedRows = [];
		sentRows = [];
		goneRows = [];
		noAwardInARow = 0;
		noAwardTotal = 0;
		lostInARow = 0;
		keyRows = [];
		inFlight = [];
		inFlightSince = [];
		dropped = [];
		done = 0;
		failure = "";
		busy = true;
		holdRefreshes(f);
		log.quiet = true;
		runStarted = haxe.Timer.stamp();
		log.add((open ? "open" : "abandon") + " start: " + target + " " + chest.name + " (asked " + n + ", " + ids.length + " available) rows " + queue.join(",") + " | "
			+ ChestLog.describe(f));
		progress = show(Popup.plain(f, "", function(p:Popup) {
			p.setTitle(open ? "Open" : "Abandon", open ? Look.GREEN : Look.RED, " more");
			showProgress();
		}));
		sendNext = true;
	}

	/** The progress line, in the middle of the popup's message area. */
	function showProgress():Void {
		if (progress == null || !progress.isReady())
			return;
		if (progressBox != null && progressBox.parent != null)
			progressBox.parent.removeChild(progressBox);
		var line = [new Segment(progressText(), progress.messageColor(), progress.messageFilters())];
		var size = progress.messageSize() * 1.2;
		// The line on top, STOP centered under it.
		var buttonHeight = 46.;
		var area = progress.fit(size * 3 + buttonHeight + 14, true);
		progressBox = Look.richText(progress.art, line, new Rectangle(area.x, area.y, area.width, size * 3), size);
		if (stopButton == null) {
			var width = 170.;
			stopButton = Look.button(facade(), progress.art, "STOP", new Rectangle(area.x + (area.width - width) / 2, area.y + size * 3 + 6, width, buttonHeight),
				function() stopRun("you pressed STOP"), null, null, Look.RED_BUTTON);
		}
	}

	/** STOP: no new requests; the results show as soon as the ones already sent answer. */
	function stopRun(why:String):Void {
		if (!busy || stopAt > 0)
			return;
		stopAt = haxe.Timer.stamp();
		queue = [];
		if (failure == "")
			failure = why;
		log.add((runOpen ? "open" : "abandon") + ": stopping (" + why + ") at " + done + " / " + target + " (" + inFlight.length + " requests and "
			+ sellIds.length + " sales still waiting)");
		sendNext = true;
	}

	function progressText():String {
		return (runOpen ? "OPENING " : "ABANDONING ") + done + " / " + target + "...";
	}

	/**
	 * Keeps up to PARALLEL drop requests waiting for the server at once (each one is its own chest row, so
	 * they do not depend on each other). After a failure no new request starts; the run ends once the
	 * requests already sent have answered.
	 */
	function send(now:Float):Void {
		var f = facade();
		var inv = ChestLog.inventory(f);
		if (inv == null && failure == "")
			failure = "the account is not loaded";
		if (runOpen)
			judgeWaiting(false);
		while (failure == "" && queue.length > 0 && inFlight.length < PARALLEL) {
			if (runOpen) {
				var block = openBlock(inv);
				if (block != "") {
					// Wait for the requests and sales already sent (a sale frees a place); stop when none is left.
					if (inFlight.length == 0 && sellIds.length == 0) {
						failure = block;
						log.add("open: stopping, " + block);
					}
					break;
				}
			}
			var id = queue.shift();
			if (sentRows.indexOf(id) < 0)
				sentRows.push(id);
			inFlight.push(id);
			inFlightSince.push(now);
			var errorsBefore = log.lastErrorAt;
			try {
				if (runOpen)
					openOne(inv, id, errorsBefore);
				else
					inv.dropChest(cast id, function(row:Dynamic, details:Dynamic) {
						replied(id, true, errorsBefore);
					}, function() {
						replied(id, false, errorsBefore);
					});
			} catch (error:Dynamic) {
				log.add((runOpen ? "open" : "abandon") + ": request for chest row " + id + " failed to start: " + Std.string(error));
				failure = "the request could not be sent";
				var at = inFlight.indexOf(id);
				if (at >= 0) {
					inFlight.splice(at, 1);
					inFlightSince.splice(at, 1);
				}
			}
		}
		if (inFlight.length == 0 && sellIds.length == 0 && (queue.length == 0 || failure != "")) {
			if (runOpen && unjudged.length > 0) {
				judgeWaiting(true);
				// A late weapon may just have been sent for sale: finish once that answer is in.
				if (sellIds.length > 0)
					return;
			}
			finish();
		}
	}

	function replied(id:Int, ok:Bool, errorsBefore:Float):Void {
		var at = inFlight.indexOf(id);
		if (!busy || at < 0)
			return;
		var ms = Std.int((haxe.Timer.stamp() - inFlightSince[at]) * 1000);
		inFlight.splice(at, 1);
		inFlightSince.splice(at, 1);
		if (!ok) {
			var reason = log.lastErrorAt > errorsBefore ? log.lastError : "server error";
			log.add("abandon: chest row " + id + " FAILED after " + ms + " ms: " + reason);
			if (failure == "")
				failure = reason;
			sendNext = true;
			return;
		}
		done++;
		dropped.push(id);
		removeRow(id);
		log.add("abandon: chest row " + id + " dropped (" + done + "/" + target + ", " + inFlight.length + " still waiting) in " + ms + " ms");
		showProgress();
		sendNext = true;
	}

	/** Another chest of this run's type that was not sent yet, or 0. */
	function replacement():Int {
		for (id in Chests.ids(facade(), kind.gmId))
			if (sentRows.indexOf(id) < 0 && queue.indexOf(id) < 0 && inFlight.indexOf(id) < 0 && goneRows.indexOf(id) < 0)
				return id;
		return 0;
	}

	function removeRow(id:Int):Void {
		try {
			var inv = ChestLog.inventory(facade());
			if (inv != null)
				inv.removeChestRow(cast id);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not remove an abandoned chest from the list", error);
		}
	}

	function finish():Void {
		busy = false;
		log.quiet = false;
		queue = [];
		// Answers can arrive out of order, and each one reloads the whole account: an older answer could put
		// back a chest another request already dropped. Remove every dropped chest once more.
		// Replies can arrive out of order, and each one reloads the whole account: an older reply could put back a
		// chest that was already opened or dropped. Remove every one of them once more, and the gone ones too.
		for (id in dropped)
			removeRow(id);
		for (id in goneRows)
			removeRow(id);
		var f = facade();
		var seconds = Math.round((haxe.Timer.stamp() - runStarted) * 10) / 10;
		log.add((runOpen ? "open" : "abandon") + " end: " + done + " of " + target + " " + kind.name + " in " + seconds + " s"
			+ (failure == "" ? "" : ", stopped: " + failure) + " | " + ChestLog.describe(f));
		// The progress popup closes before the result shows, so nothing stays open behind it.
		if (progress != null)
			progress.close();
		progress = null;
		if (stopButton != null)
			stopButton.destroy();
		stopButton = null;
		stopAt = 0;
		progressBox = null;
		releaseRefreshes(true);
		try
			refreshInventory()
		catch (error:Dynamic)
			ErrorLog.report("Could not refresh the inventory", error);
		var chest = kind;
		var count = done;
		var reason = failure;
		if (runOpen) {
			if (noAwardTotal > 0)
				log.add("open: " + noAwardTotal + " opens gave nothing (full rewards) and were opened again");
			var own = count - keysBought;
			log.add("open totals: " + count + " opened, " + (own < 0 ? 0 : own) + " with own keys, " + keysBought + " paid with coins ("
				+ coinsSpent + " coins)");
			if (soldCount > 0 || sellFailed > 0)
				log.add("auto sell totals: " + soldCount + " sold for " + soldCoins + " coins, " + sellFailed + " not sold (kept)");
			openResults(f, chest, count, reason, resultOrder(), noAwardTotal, soldCount, soldCoins);
			return;
		}
		show(Popup.one(f, "CHEST_HUNTER_DONE", "OK", null, function(p:Popup) {
			p.setTitle("Abandon", Look.RED, " more");
			// The amount on its own bigger row, the result under it, and why it stopped early if it did.
			var list:Array<Array<Segment>> = [];
			var bigRow = -1;
			if (count > 0) {
				bigRow = 0;
				list.push(amountSegments(chest, count, p, ""));
				list.push([
					new Segment(count == 1 ? "has been successfully abandoned" : "have been successfully abandoned", p.messageColor(), p.messageFilters())
				]);
			} else {
				list.push([new Segment("No chests were abandoned", p.messageColor(), p.messageFilters())]);
			}
			if (reason != "")
				list.push([new Segment("Stopped: " + reason, 0xFF6A5A, p.messageFilters())]);
			rows(p, list, bigRow, true);
		}));
	}

	public function dispose():Void {
		busy = false;
		releaseRefreshes(false);
		log.quiet = false;
		for (p in popups)
			p.close();
		popups = [];
		clearPicker();
		closeResults();
	}
}
