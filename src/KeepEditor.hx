package mods.chest_hunter;

import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.SwfAsset;
import brain.uI.UIButton;
import brain.uI.UIObject;
import facade.DBFacade;
import facade.GameMasterLocale;
import gameMasterDictionary.GMWeaponItem;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;
import uI.inventory.UITapHoldTooltip;

/**
 * The auto keep / sell settings of one hero: every weapon the hero can use, in two columns. Each row has the
 * weapon's picture in an inventory frame, its name with its TAP and HOLD abilities (the game's icons and
 * pop-ups), and its plan with OFF / ON / EDIT. ON (the default) applies the plan; OFF keeps everything (no
 * automatic action). EDIT opens the plan (auto keep / sell all, or keep some) and leaves OFF / ON as it is.
 * Changes are kept only when SAVE is pressed.
 */
class KeepEditor {
	static inline var ABILITY_SWF = "Resources/Art2D/Icons/weapon_ability/db_icons_weapon_ability.swf";

	/** The legendary rarity background of the inventory tiles (game data: Rarity LEGENDARY). */
	public static inline var LEGENDARY_BACKGROUND_SWF = "Resources/Art2D/UI/db_UI_town.swf";

	public static inline var LEGENDARY_BACKGROUND = "legendary_background_icon";

	var facade:DBFacade;
	var settings:KeepSettings;
	var log:ChestLog;
	var account:String;
	var hero:String;
	var weapons:Array<GMWeaponItem> = [];
	var modes:Array<String> = [];
	/** EDIT rules by weapon, and which ones were changed here (1) and get saved. */
	var rules:Array<KeepRule> = [];
	var edited:Array<Int> = [];
	var ruleEditor:RuleEditor;
	var show:Popup->Popup;
	var inventory:Dynamic;
	var heroName = "";

	var loader:AssetLoadingComponent;
	var rowButtons:Array<Array<UIButton>> = [];
	var plans:Array<Sprite> = [];
	var planRects:Array<Rectangle> = [];
	var abilities:Array<UIObject> = [];
	var tips:Array<UITapHoldTooltip> = [];
	var popup:Popup;
	var art:Sprite;
	var stopOnWanted = "yes";
	var stopButtons:Array<UIButton> = [];
	var stopArea:Rectangle;
	var stopLeft = 0.;
	/** Rows go into the scrolling list; their positions are relative to its top left. */
	var rows:Sprite;
	var originX = 0.;
	var originY = 0.;
	var scroller:Scroller;
	var filters:Array<openfl.filters.BitmapFilter>;
	var disposed = false;

	public function new(facade:DBFacade, settings:KeepSettings, log:ChestLog) {
		this.facade = facade;
		this.settings = settings;
		this.log = log;
	}

	/**
	 * Weapons the hero can equip that have a legendary version (the ones chests give), in the game's order,
	 * each name once. The rarity of an opened weapon does not matter here: the settings are per weapon.
	 */
	public static function weaponsFor(f:DBFacade, avatar:account.AvatarInfo):Array<GMWeaponItem> {
		var list:Array<GMWeaponItem> = [];
		var names:Array<String> = [];
		var inv = ChestLog.inventory(f);
		if (inv == null || avatar == null)
			return list;
		var all = f.gameMaster.WeaponItems;
		for (i in 0...all.length) {
			var w = all[i];
			if (w == null || w.MasterType == null)
				continue;
			if (!inv.canAvatarEquipThisMasterType(avatar, w.MasterType))
				continue;
			if (legendaryOf(w) == null)
				continue;
			var name = Std.string(w.Name);
			if (names.indexOf(name) >= 0)
				continue;
			names.push(name);
			list.push(w);
		}
		return list;
	}

	/** The weapon's legendary look (its best version), or null when it has none. */
	public static function legendaryOf(w:GMWeaponItem):gameMasterDictionary.GMWeaponAesthetic {
		var looks = w.WeaponAestheticList;
		if (looks == null)
			return null;
		for (i in 0...looks.length)
			if (looks[i] != null && looks[i].IsLegendary)
				return looks[i];
		return null;
	}

	public function open(avatar:account.AvatarInfo, show:Popup->Popup, inventory:Dynamic):Void {
		account = Std.string(facade.dbAccountInfo.id);
		hero = avatar.gmHero == null ? "HERO" : Std.string(avatar.gmHero.Constant);
		weapons = weaponsFor(facade, avatar);
		modes = [];
		rules = [];
		edited = [];
		for (w in weapons) {
			modes.push(settings.mode(account, hero, w.Constant));
			rules.push(settings.rule(account, hero, w.Constant));
			edited.push(0);
		}
		this.show = show;
		this.inventory = inventory;
		stopOnWanted = settings.stopOnWanted(account);
		heroName = avatar.gmHero == null ? "hero" : Std.string(avatar.gmHero.Name);
		log.add("auto keep settings opened for " + heroName + ": " + weapons.length + " weapons");
		showPopup();
	}

	function showPopup():Void {
		popup = show(Popup.two(facade, "CHEST_HUNTER_KEEP_SETTINGS", "SAVE", function() save(), "CANCEL", function() cancel(), function(p:Popup) {
			try
				build(p, heroName, inventory)
			catch (error:Dynamic)
				ErrorLog.report("Could not build the auto keep settings", error);
		}));
	}

	/** Open while the settings popup or its "leave without saving?" question is shown. */
	public function isOpen():Bool {
		return (popup != null && popup.open()) || (leavePopup != null && leavePopup.open());
	}

	var leavePopup:Popup;

	/** CANCEL: with 2 or more weapons changed since the last SAVE, asks first; BACK reopens it as it was. */
	function cancel():Void {
		var changed = changedCount();
		dispose();
		if (changed < 2)
			return;
		log.add("auto keep settings: CANCEL with " + changed + " weapons changed; asking before leaving");
		leavePopup = show(Popup.two(facade, "CHEST_HUNTER_KEEP_LEAVE", "LEAVE", function() leave(), "BACK", function() back(), function(p:Popup) {
			p.setTitle("Auto keep", Look.GREEN, " / sell - " + heroName);
			p.swapButtons();
			var size = p.messageSize();
			var lines:Array<Segment> = [
				new Segment("Changes are not saved yet. ", p.messageColor(), p.messageFilters()),
				new Segment("(" + changed + " weapons changed) ", Look.YELLOW, p.messageFilters()),
				new Segment("Do you still want to leave?", p.messageColor(), p.messageFilters())
			];
			Look.richText(p.art, lines, p.compact(size * 3.2), size);
		}));
	}

	function leave():Void {
		leavePopup = null;
		log.add("auto keep settings: left without saving");
	}

	/** Shows the settings again with every change still there. */
	function back():Void {
		leavePopup = null;
		disposed = false;
		ruleEditor = null;
		rowButtons = [];
		plans = [];
		planRects = [];
		abilities = [];
		tips = [];
		stopButtons = [];
		stopArea = null;
		showPopup();
	}

	/** Weapons whose OFF / ON or plan differs from what is saved. */
	function changedCount():Int {
		var count = 0;
		for (i in 0...weapons.length) {
			var constant = weapons[i].Constant;
			if (modes[i] != settings.mode(account, hero, constant) || (edited[i] == 1 && !same(rules[i], settings.rule(account, hero, constant))))
				count++;
		}
		return count;
	}

	static function same(a:KeepRule, b:KeepRule):Bool {
		if (a.action != b.action || a.all != b.all || a.minimum != b.minimum || a.preferred.length != b.preferred.length)
			return false;
		for (p in a.preferred)
			if (b.preferred.indexOf(p) < 0)
				return false;
		return true;
	}

	/** Releases the EDIT popup once it is closed (also with Escape or the controller's back button). */
	public function frame():Void {
		if (ruleEditor != null && !ruleEditor.isOpen()) {
			ruleEditor.dispose();
			ruleEditor = null;
		}
	}

	function build(p:Popup, heroName:String, inventory:Dynamic):Void {
		art = p.art;
		filters = p.messageFilters();
		p.setTitle("Auto keep", Look.GREEN, " / sell - " + heroName);
		p.swapButtons();
		loader = new AssetLoadingComponent(facade);
		var count = weapons.length;
		var perColumn = Math.ceil(count / 2);
		var titleHeight = 40.;
		var rowHeight = 62.;
		var rowGap = 12.;
		// Wide enough for two columns of rows, without empty space at the sides.
		p.widen(1000);
		var inside = p.inside();
		var listHeight = perColumn * (rowHeight + rowGap);
		var area = p.fit(titleHeight + listHeight + 4, true);
		// When the rows do not fit above SAVE / CANCEL, they scroll (and leave room for the scroll bar).
		var view = new Rectangle(inside.x, area.y + titleHeight, inside.width, area.bottom - area.y - titleHeight);
		var scrolls = listHeight > view.height + 1;
		scroller = new Scroller(art, view, rowHeight + rowGap);
		rows = scroller.content;
		originX = view.x;
		originY = view.y;
		var middle = 34.;
		var usable = scrolls ? inside.width - Scroller.BAR : inside.width;
		var columnWidth = (usable - middle) / 2;
		var swf:SwfAsset = inventory == null ? null : cast Reflect.field(inventory, "mSwfAsset");
		var tooltipClass:Dynamic = swf == null ? null : swf.getClass("DR_charge_tooltip");
		var frame:openfl.display.BitmapData = null;
		var slotBounds:Rectangle = null;
		var painted:Rectangle = null;
		var grid:Dynamic = inventory == null ? null : Reflect.field(inventory, "mInventoryGridElements");
		var slot:MovieClip = grid == null ? null : cast grid[0];
		if (slot != null) {
			frame = Frame.copy(slot);
			slotBounds = Frame.bounds(slot);
			painted = Frame.painted(slot, frame);
		}
		// The line between the two big columns.
		var line = new Sprite();
		line.graphics.lineStyle(3, 0x2A1505, 0.8);
		line.graphics.moveTo(inside.x + columnWidth + middle / 2, area.y);
		line.graphics.lineTo(inside.x + columnWidth + middle / 2, view.bottom);
		line.mouseEnabled = false;
		art.addChild(line);
		var yellow = p.title == null ? Look.YELLOW : p.title.textColor;
		for (c in 0...2) {
			var x = inside.x + c * (columnWidth + middle);
			var typeWidth = columnWidth - planWidth(rowHeight, columnWidth);
			Look.richText(art, [new Segment("Weapon type", yellow, filters)], new Rectangle(x, area.y, typeWidth, titleHeight), 22, false);
			Look.richText(art, [new Segment("Plan", yellow, filters)], new Rectangle(x + typeWidth, area.y, columnWidth - typeWidth, titleHeight), 22, false);
		}
		for (i in 0...count) {
			var c = i < perColumn ? 0 : 1;
			var r = c == 0 ? i : i - perColumn;
			var x = inside.x + c * (columnWidth + middle);
			var y = area.y + titleHeight + r * (rowHeight + rowGap);
			row(i, x - originX, y - originY, columnWidth, rowHeight, frame, slotBounds, painted, tooltipClass);
		}
		scroller.done(art, listHeight);
		// "Stop when receiving a wanted weapon?" left of SAVE: a weapon kept for its preferred modifiers ends the run.
		if (p.left != null && p.left.root != null) {
			var saveBounds = p.left.root.getBounds(art);
			// One row, close to the left edge: the question, then small NO / YES buttons.
			var left = inside.x - inside.width * 0.035;
			stopArea = new Rectangle(left, saveBounds.y, Math.max(120, saveBounds.x - left - 20), saveBounds.height);
			// Two lines, shrunk until they fit the row height and leave room for NO / YES before SAVE.
			var question = new TextField();
			question.embedFonts = Look.embedded;
			question.selectable = false;
			question.mouseEnabled = false;
			question.multiline = true;
			question.autoSize = "none";
			var buttonsWidth = stopArea.height * 0.5 * 1.5 * 2 + 10 + 6;
			var size = 12;
			while (true) {
				question.defaultTextFormat = new TextFormat(Look.font, size, 0xFFFFFF, true);
				question.width = 600;
				question.text = "STOP WHEN RECEIVING\nA WANTED WEAPON?";
				question.setTextFormat(question.defaultTextFormat);
				var fits = question.textHeight <= stopArea.height * 0.9 && question.textWidth + 16 + buttonsWidth <= stopArea.width;
				if (fits || size <= 9)
					break;
				size--;
			}
			question.width = question.textWidth + 16;
			question.height = question.textHeight + 10;
			question.filters = [Look.outline()];
			question.x = stopArea.x;
			question.y = stopArea.y + (stopArea.height - question.height) / 2;
			art.addChild(question);
			stopLeft = question.x + question.width + 6;
			drawStop();
		}
	}

	/** NO (red when picked) and YES (green when picked); the other one grey. */
	function drawStop():Void {
		for (b in stopButtons) {
			if (b.root != null && b.root.parent != null)
				b.root.parent.removeChild(b.root);
			b.destroy();
		}
		stopButtons = [];
		if (stopArea == null || disposed)
			return;
		var h = stopArea.height * 0.5;
		var w = h * 1.5;
		var left = stopLeft;
		var y = stopArea.y + (stopArea.height - h) / 2;
		var caption = h * 0.5;
		stopButtons.push(Look.button(facade, art, "No", new Rectangle(left, y, w, h), function() pickStop("no"), caption, null,
			stopOnWanted == "no" ? Look.RED_BUTTON : Look.GREY_BUTTON));
		stopButtons.push(Look.button(facade, art, "Yes", new Rectangle(left + w + 10, y, w, h), function() pickStop("yes"), caption, null,
			stopOnWanted == "yes" ? Look.GREEN_BUTTON : Look.GREY_BUTTON));
	}

	function pickStop(value:String):Void {
		if (stopOnWanted == value)
			return;
		stopOnWanted = value;
		drawStop();
	}

	function row(i:Int, x:Float, y:Float, width:Float, height:Float, frame:openfl.display.BitmapData, slotBounds:Rectangle, painted:Rectangle,
			tooltipClass:Dynamic):Void {
		var weapon = weapons[i];
		var aesthetic = legendaryOf(weapon);
		// Picture: the inventory frame, the legendary background and the weapon's legendary look.
		var tile = new Sprite();
		tile.mouseEnabled = false;
		tile.mouseChildren = false;
		rows.addChild(tile);
		if (frame != null && painted != null) {
			var bitmap = new openfl.display.Bitmap(frame);
			bitmap.smoothing = true;
			var scale = height / Math.max(painted.width, painted.height);
			bitmap.scaleX = bitmap.scaleY = scale / Frame.SCALE;
			bitmap.x = x - (painted.x - slotBounds.x) * scale;
			bitmap.y = y - (painted.y - slotBounds.y) * scale;
			tile.addChild(bitmap);
		}
		var inner = new Rectangle(x + height * 0.08, y + height * 0.08, height * 0.84, height * 0.84);
		var back = new Sprite();
		var front = new Sprite();
		tile.addChild(back);
		tile.addChild(front);
		load(LEGENDARY_BACKGROUND_SWF, LEGENDARY_BACKGROUND, back, inner, true);
		var iconBox = new Rectangle(x + height * 0.12, y + height * 0.12, height * 0.76, height * 0.76);
		if (aesthetic != null && aesthetic.IconSwf != null && aesthetic.IconSwf != "")
			load(aesthetic.IconSwf, aesthetic.IconName, front, iconBox, false);
		// Name, then the TAP and HOLD abilities under it.
		var infoX = x + height + 12;
		// Weapon picture and name on the left, the plan on the right of the column.
		var typeWidth = width - planWidth(height, width);
		var name = new TextField();
		var size = Std.int(Math.max(13, height * 0.24));
		name.defaultTextFormat = new TextFormat(Look.font, size, 0xFFFFFF, true);
		name.embedFonts = Look.embedded;
		name.selectable = false;
		name.mouseEnabled = false;
		name.autoSize = "none";
		name.width = 600;
		name.text = Std.string(weapon.Name).toUpperCase();
		var room = x + typeWidth - infoX - 6;
		while (name.textWidth + size * 0.6 + 8 > room && size > 10) {
			size--;
			name.defaultTextFormat = new TextFormat(Look.font, size, 0xFFFFFF, true);
			name.setTextFormat(name.defaultTextFormat);
		}
		name.width = Math.min(name.textWidth + size * 0.6 + 8, room);
		name.height = name.textHeight + size * 0.3 + 6;
		name.filters = [Look.outline()];
		name.x = infoX;
		name.y = y + height * 0.04;
		rows.addChild(name);
		var icon = height * 0.44;
		var iconY = y + height - icon - height * 0.04;
		ability(weapon.TapIcon, infoX, iconY, icon, tooltipClass, "WEAPON_ITEM_TAP_TITLE", "WEAPON_ITEM_TAP_DESCRIPTION", weapon, false);
		ability(weapon.HoldIcon, infoX + icon + 10, iconY, icon, tooltipClass, "", "WEAPON_ITEM_HOLD_DESCRIPTION", weapon, true);
		// Plan: what happens to this weapon, then OFF / ON / EDIT.
		var plan = new Sprite();
		rows.addChild(plan);
		plans.push(plan);
		planRects.push(new Rectangle(x + typeWidth, y, width - typeWidth, height));
		rowButtons.push([]);
		drawPlan(i);
	}

	function ability(iconName:String, x:Float, y:Float, size:Float, tooltipClass:Dynamic, titleKey:String, descriptionKey:String, weapon:GMWeaponItem,
			hold:Bool):Void {
		if (iconName == null || iconName == "")
			return;
		var holder = new MovieClip();
		holder.x = x;
		holder.y = y;
		holder.graphics.beginFill(0, 0.01);
		holder.graphics.drawRect(0, 0, size, size);
		holder.graphics.endFill();
		rows.addChild(holder);
		load(ABILITY_SWF, iconName, holder, new Rectangle(0, 0, size, size), true);
		if (tooltipClass == null)
			return;
		try {
			var tip = new UITapHoldTooltip(facade, tooltipClass);
			var title = hold
				? (weapon.WeaponController != null ? GameMasterLocale.getGameMasterSubString("WEAPON_ITEM_CONTROLLER", weapon.WeaponController) : weapon.HoldTitle)
				: GameMasterLocale.getGameMasterSubString(titleKey, weapon.Constant);
			tip.setValues(title == null ? "" : title, GameMasterLocale.getGameMasterSubString(descriptionKey, weapon.Constant));
			var owner = new UIObject(facade, holder);
			owner.tooltip = tip;
			owner.tooltipPos = new Point(size / 2, size);
			tips.push(tip);
			abilities.push(owner);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not add an ability pop-up", error);
		}
	}

	function load(swfPath:String, symbol:String, host:Sprite, rect:Rectangle, frameless:Bool):Void {
		var owner = loader;
		loader.getSwfAsset(DBFacade.buildFullDownloadPath(swfPath), function(asset:SwfAsset) {
			if (disposed || owner != loader)
				return;
			try {
				var clip:MovieClip = cast asset.instantiateRuntimeSymbol(symbol, []);
				if (clip == null)
					return;
				// The legendary background keeps its own animation (its turning rays); pictures stand still.
				if (symbol != LEGENDARY_BACKGROUND)
					clip.stop();
				host.addChild(clip);
				if (symbol == LEGENDARY_BACKGROUND && clip.numChildren > 0)
					fitBy(clip, clip.getChildAt(0), rect);
				else
					NativeUI.fit(clip, rect);
			} catch (error:Dynamic) {
				ErrorLog.report("Could not draw a weapon picture", error);
			}
		});
	}

	/** The plan part of a column: room for the three buttons, never more than half the column. */
	static function planWidth(rowHeight:Float, columnWidth:Float):Float {
		return Math.min(columnWidth * 0.5, rowHeight * 0.44 * 2.2 * 3 + 12);
	}

	/** Scales a clip so one of its parts (the background's square) fills the rectangle; the rest may reach out. */
	public static function fitBy(clip:MovieClip, part:openfl.display.DisplayObject, rect:Rectangle):Void {
		clip.scaleX = clip.scaleY = 1;
		var b = part.getBounds(clip);
		if (b.width <= 0 || b.height <= 0) {
			NativeUI.fit(clip, rect);
			return;
		}
		var scale = Math.min(rect.width / b.width, rect.height / b.height);
		clip.scaleX = clip.scaleY = scale;
		clip.x = rect.x + (rect.width - b.width * scale) / 2 - b.x * scale;
		clip.y = rect.y + (rect.height - b.height * scale) / 2 - b.y * scale;
	}

	/** The plan text ("AUTO KEEP ALL", KEEP in green) and the three buttons; redrawn when the mode changes. */
	function drawPlan(i:Int):Void {
		var plan = plans[i];
		var rect = planRects[i];
		for (b in rowButtons[i]) {
			if (b.root != null && b.root.parent != null)
				b.root.parent.removeChild(b.root);
			b.destroy();
		}
		rowButtons[i] = [];
		while (plan.numChildren > 0)
			plan.removeChildAt(0);
		var mode = modes[i];
		var textHeight = rect.height * 0.46;
		var segments:Array<Segment> = [];
		if (mode == KeepSettings.OFF)
			segments.push(new Segment("Off - keeps all", 0xB4B4B4, filters));
		else {
			// ON: the plan set with EDIT (auto keep all when never edited).
			var r = rules[i];
			segments.push(new Segment("Auto ", 0xFFFFFF, filters));
			if (r.all != "off" && r.action == KeepRule.SELL) {
				segments.push(new Segment("sell", 0xFF4A4A, filters));
				segments.push(new Segment(" all", 0xFFFFFF, filters));
			} else if (r.all != "off" || r.preferred.length == 0) {
				segments.push(new Segment("keep", 0x2BE02B, filters));
				segments.push(new Segment(" all", 0xFFFFFF, filters));
			} else {
				segments.push(new Segment("keep", 0x2BE02B, filters));
				segments.push(new Segment(" " + r.needed() + "+ of " + r.preferred.length, 0xFFFFFF, filters));
			}
		}
		Look.richText(plan, segments, new Rectangle(rect.x, rect.y, rect.width, textHeight), Math.max(14, rect.height * 0.24), false);
		var gap = 6.;
		var h = rect.height * 0.44;
		var w = (rect.width - gap * 2) / 3;
		var y = rect.bottom - h - rect.height * 0.04;
		var caption = h * 0.46;
		var off = Look.button(facade, plan, "OFF", new Rectangle(rect.x, y, w, h), function() choose(i, KeepSettings.OFF), caption, null,
			mode == KeepSettings.OFF ? Look.RED_BUTTON : Look.GREY_BUTTON);
		var on = Look.button(facade, plan, "ON", new Rectangle(rect.x + w + gap, y, w, h), function() choose(i, KeepSettings.ON), caption, null,
			mode == KeepSettings.ON ? Look.GREEN_BUTTON : Look.GREY_BUTTON);
		var edit = Look.button(facade, plan, "EDIT", new Rectangle(rect.x + (w + gap) * 2, y, w, h), function() edit(i), caption, null,
			Look.BLUE_BUTTON);
		rowButtons[i] = [off, on, edit];
	}

	function choose(i:Int, mode:String):Void {
		if (disposed || modes[i] == mode)
			return;
		modes[i] = mode;
		drawPlan(i);
	}

	/** EDIT: the weapon's plan popup on top; its SAVE changes the plan, never the row's OFF / ON. */
	function edit(i:Int):Void {
		if (disposed || (ruleEditor != null && ruleEditor.isOpen()) || show == null)
			return;
		if (ruleEditor != null)
			ruleEditor.dispose();
		ruleEditor = new RuleEditor(facade, weapons[i], rules[i].copy(), log, function(r:KeepRule) {
			if (disposed)
				return;
			rules[i] = r;
			edited[i] = 1;
			drawPlan(i);
		}, function(r:KeepRule) {
			if (disposed)
				return;
			// Only the preferred modifiers and the count, saved right away; every weapon keeps its own
			// AUTO SELL / KEEP ALL choice (on disk and in this popup).
			for (k in 0...weapons.length) {
				var constant = weapons[k].Constant;
				var stored = settings.rule(account, hero, constant);
				stored.preferred = r.preferred.copy();
				stored.minimum = r.minimum;
				settings.setRule(account, hero, constant, stored);
				rules[k].preferred = r.preferred.copy();
				rules[k].minimum = r.minimum;
				drawPlan(k);
			}
			var ok = settings.save();
			log.add("auto keep: preferred modifiers and count " + (ok ? "saved" : "NOT saved") + " for all " + weapons.length + " weapons of " + hero);
		});
		ruleEditor.open(heroName, show, inventory);
	}

	function save():Void {
		for (i in 0...weapons.length) {
			settings.set(account, hero, weapons[i].Constant, modes[i]);
			if (edited[i] == 1)
				settings.setRule(account, hero, weapons[i].Constant, rules[i]);
		}
		settings.setStopOnWanted(account, stopOnWanted);
		var ok = settings.save();
		var parts:Array<String> = [];
		for (i in 0...weapons.length)
			parts.push(weapons[i].Constant + "=" + modes[i] + " (" + rules[i].describe() + ")");
		log.add("auto keep settings " + (ok ? "saved" : "NOT saved") + " for " + hero + " (stop on wanted: " + stopOnWanted + "): "
			+ parts.join(", "));
		dispose();
		// A short confirmation (or the failure) in its own small popup.
		show(Popup.one(facade, "CHEST_HUNTER_KEEP_SAVED", "OK", null, function(p:Popup) {
			p.setTitle("Auto keep", Look.GREEN, " / sell");
			var size = p.messageSize();
			var text = ok ? "Auto keep / sell settings for " + heroName + " saved" : "Auto keep / sell settings for " + heroName + " could not be saved";
			Look.richText(p.art, [new Segment(text, ok ? p.messageColor() : 0xFF6A5A, p.messageFilters())], p.compact(size * 2.6), size);
		}));
	}

	public function dispose():Void {
		if (disposed)
			return;
		disposed = true;
		if (ruleEditor != null)
			safely(function() ruleEditor.close());
		for (b in stopButtons)
			safely(function() b.destroy());
		stopButtons = [];
		for (list in rowButtons)
			for (b in list)
				safely(function() b.destroy());
		rowButtons = [];
		for (o in abilities)
			safely(function() o.destroy());
		abilities = [];
		for (t in tips)
			safely(function() t.destroy());
		tips = [];
		if (loader != null)
			loader.destroy();
		loader = null;
		if (scroller != null)
			scroller.dispose();
		scroller = null;
	}

	static function safely(step:Void->Void):Void {
		try
			step()
		catch (error:Dynamic)
			ErrorLog.report("Could not clear part of the auto keep settings", error);
	}
}
