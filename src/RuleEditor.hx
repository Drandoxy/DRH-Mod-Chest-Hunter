package mods.chest_hunter;

import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.SwfAsset;
import brain.uI.UIButton;
import facade.DBFacade;
import gameMasterDictionary.GMWeaponItem;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.filters.GlowFilter;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;

/**
 * EDIT (keep some) of one weapon type: AUTO SELL / KEEP, ALL OFF / ON, and under it the keep some settings:
 * the preferred modifiers (ticked boxes) and how many of them a weapon needs to be kept (1 to 3). The keep
 * some part is greyed out and locked while ALL is ON; its choices are kept either way. SAVE hands the rule
 * back to the settings popup, which writes it with its own SAVE.
 */
class RuleEditor {
	static inline var MODIFIER_SWF = "Resources/Art2D/Icons/Modifier/db_icons_modifier.swf";
	static inline var BUTTON_HEIGHT = 42.;
	static inline var COUNT_HEIGHT = 36.;
	static inline var BOX_PAD = 12.;
	static inline var LABEL_DROP = 5.;
	static inline var TOAST_SECONDS = 5.;

	var facade:DBFacade;
	var weapon:GMWeaponItem;
	var rule:KeepRule;
	var done:KeepRule->Void;
	var log:ChestLog;
	var choices:Array<ModifierChoice> = [];

	var popup:Popup;
	var art:Sprite;
	var loader:AssetLoadingComponent;
	var disposed = false;
	var filters:Array<openfl.filters.BitmapFilter>;

	// AUTO SELL / KEEP and ALL OFF / ON.
	var topButtons:Array<UIButton> = [];
	var sellRect:Rectangle;
	var keepRect:Rectangle;
	var offRect:Rectangle;
	var onRect:Rectangle;

	// Keep some: the list and the "at least N" line, greyed out while ALL is ON.
	var section:Sprite;
	var scroller:Scroller;
	var boxes:Array<Sprite> = [];
	var boxSizes:Array<Float> = [];
	var countArea:Rectangle;
	var countParts:Array<openfl.display.DisplayObject> = [];
	var countButtons:Array<UIButton> = [];
	var applyRect:Rectangle;
	var applyButton:UIButton;
	/** APPLY FOR ALL WEAPONS: the rule for every weapon of the hero. */
	var doneAll:KeepRule->Void;

	public function new(facade:DBFacade, weapon:GMWeaponItem, rule:KeepRule, log:ChestLog, done:KeepRule->Void, doneAll:KeepRule->Void) {
		this.doneAll = doneAll;
		this.facade = facade;
		this.weapon = weapon;
		this.rule = rule;
		this.log = log;
		this.done = done;
	}

	var heroName = "";

	public function open(heroName:String, show:Popup->Popup, inventory:Dynamic):Void {
		this.heroName = heroName;
		choices = ModifierList.choicesFor(facade, Std.string(weapon.Name));
		popup = show(Popup.two(facade, "CHEST_HUNTER_KEEP_RULE", "SAVE", function() save(), "CANCEL", function() dispose(), function(p:Popup) {
			try
				build(p, heroName, inventory)
			catch (error:Dynamic)
				ErrorLog.report("Could not build the keep some settings", error);
		}));
	}

	public function isOpen():Bool {
		return popup != null && popup.open();
	}

	function editable():Bool {
		return rule.all == "off";
	}

	function build(p:Popup, heroName:String, inventory:Dynamic):Void {
		art = p.art;
		filters = p.messageFilters();
		p.setTitle("Auto keep", Look.GREEN, " / sell - " + heroName);
		p.swapButtons();
		loader = new AssetLoadingComponent(facade);
		p.widen(1000);
		var inside = p.inside();
		var yellow = p.title == null ? Look.YELLOW : p.title.textColor;
		var picture = 92.;
		// Picture, then a separating line under the whole header.
		var headHeight = picture + 30;
		var subHeight = 22.;
		var descHeight = 20.;
		var columnHead = 26.;
		var rowHeight = 50.;
		var rowGap = 8.;
		var bottomHeight = 56.;
		// Main (starred) modifiers in the first column, extra (legendary) ones in the second.
		var mains:Array<Int> = [];
		var extras:Array<Int> = [];
		for (i in 0...choices.length)
			if (choices[i].legendary == 1)
				extras.push(i);
			else
				mains.push(i);
		var perColumn = mains.length > extras.length ? mains.length : extras.length;
		var listHeight = perColumn * (rowHeight + rowGap);
		var fixed = headHeight - 8 + subHeight + descHeight + columnHead + 12 + bottomHeight;
		var area = p.fit(fixed + listHeight + 4, true);
		var x0 = inside.x;
		var top = area.y;
		// The weapon's legendary picture in an inventory frame, its name next to it.
		picturePart(new Rectangle(x0, top, picture, picture), inventory);
		var right = x0 + picture + 18;
		label(art, Std.string(weapon.Name), right, top - 4, 22, 0xFFFFFF);
		// Under the name: a box with AUTO [SELL] [KEEP] ALL, then [OFF] [ON] further right.
		var y = top + picture - BUTTON_HEIGHT - 4;
		var pad = 12.;
		var x = right + pad;
		var auto = label(art, "Auto", x, 0, 22, 0xFFFFFF);
		auto.y = y + (BUTTON_HEIGHT - auto.height) / 2 + LABEL_DROP;
		x = x + auto.width + 4;
		var w = 104.;
		sellRect = new Rectangle(x, y, w, BUTTON_HEIGHT);
		keepRect = new Rectangle(x + w + 8, y, w, BUTTON_HEIGHT);
		x = keepRect.right + 14;
		var allLabel = label(art, "All", x, 0, 22, 0xFFFFFF);
		allLabel.y = y + (BUTTON_HEIGHT - allLabel.height) / 2 + LABEL_DROP;
		var groupBox = box(art, new Rectangle(right, y - 8, allLabel.x + allLabel.width - 2 + pad - right, BUTTON_HEIGHT + 16));
		art.setChildIndex(groupBox, art.getChildIndex(auto));
		x = groupBox.x + groupBox.width + 40;
		offRect = new Rectangle(x, y, w, BUTTON_HEIGHT);
		onRect = new Rectangle(x + w + 8, y, w, BUTTON_HEIGHT);
		// A lighter box around all of it: OFF / ON belong to the AUTO SELL / KEEP ALL choice.
		var outer = box(art, new Rectangle(right - 10, y - 16, onRect.right + 16 - (right - 10), BUTTON_HEIGHT + 32), 1);
		art.setChildIndex(outer, art.getChildIndex(groupBox));
		drawTop();
		// The line between the header and the keep settings.
		var line = new Sprite();
		line.mouseEnabled = false;
		line.graphics.lineStyle(3, 0x2A1505, 0.8);
		line.graphics.moveTo(x0, top + picture + 21);
		line.graphics.lineTo(inside.right, top + picture + 21);
		art.addChild(line);
		// Keep some: always shown, locked while ALL is ON.
		section = new Sprite();
		art.addChild(section);
		var sy = top + headHeight - 8;
		label(section, "\"Auto keep\" settings", x0, sy, 17, yellow);
		sy = sy + subHeight;
		label(section, "Select all preferred modifiers", x0, sy, 13, 0xFFFFFF);
		sy = sy + descHeight;
		var headY = sy;
		sy = sy + columnHead;
		var bottomY = area.bottom - bottomHeight;
		var view = new Rectangle(x0, sy, inside.width, Math.max(rowHeight, bottomY - 12 - sy));
		var scrolls = listHeight > view.height + 1;
		scroller = new Scroller(section, view, rowHeight + rowGap);
		var usable = scrolls ? inside.width - Scroller.BAR : inside.width;
		var middle = 24.;
		var columnWidth = (usable - middle) / 2;
		boxes = [];
		boxSizes = [];
		for (i in 0...choices.length) {
			boxes.push(null);
			boxSizes.push(0.);
		}
		for (r in 0...mains.length)
			modifierRow(mains[r], 0, r * (rowHeight + rowGap), columnWidth, rowHeight);
		for (r in 0...extras.length)
			modifierRow(extras[r], columnWidth + middle, r * (rowHeight + rowGap), columnWidth, rowHeight);
		label(section, "Main modifiers", x0 + 6, headY, 15, yellow);
		label(section, "Extra modifiers", x0 + columnWidth + middle + 6, headY, 15, yellow);
		scroller.done(section, listHeight);
		// The count line in its own box across the whole width; APPLY FOR ALL WEAPONS inside it on the right.
		// A 3 saved without an extra modifier (APPLY FOR ALL WEAPONS from another weapon) is used as 2: show 2.
		if (rule.minimum >= 3 && !rule.hasExtra())
			rule.minimum = 2;
		countArea = new Rectangle(x0, bottomY, inside.width, bottomHeight);
		var countBox = box(art, countArea);
		art.setChildIndex(countBox, art.getChildIndex(section));
		var applyWidth = 176.;
		applyRect = new Rectangle(countArea.right - BOX_PAD - applyWidth, countArea.y + (countArea.height - COUNT_HEIGHT) / 2, applyWidth, COUNT_HEIGHT);
		drawCount();
		refresh();
		log.add("auto keep: EDIT opened for " + weapon.Constant + " (" + choices.length + " modifiers): " + rule.describe());
	}

	/** Plain left-aligned text in the game font, upper case, outlined. */
	function label(parent:Sprite, value:String, x:Float, y:Float, size:Float, color:Int):TextField {
		var field = new TextField();
		field.defaultTextFormat = new TextFormat(Look.font, Std.int(size), color, true);
		field.embedFonts = Look.embedded;
		field.selectable = false;
		field.mouseEnabled = false;
		field.autoSize = "none";
		field.width = 900;
		field.text = value.toUpperCase();
		field.width = field.textWidth + size * 0.6 + 8;
		field.height = field.textHeight + size * 0.3 + 6;
		field.filters = [Look.outline()];
		field.x = x;
		field.y = y;
		parent.addChild(field);
		return field;
	}

	/** Wrapped left-aligned text, shrunk until it fits the rectangle, centered on its height. */
	function paragraph(parent:Sprite, value:String, rect:Rectangle, size:Float, color:Int):TextField {
		var field = new TextField();
		field.embedFonts = Look.embedded;
		field.selectable = false;
		field.mouseEnabled = false;
		field.multiline = true;
		field.wordWrap = true;
		field.autoSize = "none";
		field.width = rect.width;
		field.filters = [Look.outline()];
		var current = Std.int(size);
		while (true) {
			field.defaultTextFormat = new TextFormat(Look.font, current, color, true);
			field.text = value.toUpperCase();
			field.setTextFormat(field.defaultTextFormat);
			if (field.textHeight + 6 <= rect.height || current <= 9)
				break;
			current--;
		}
		field.height = Math.min(rect.height, field.textHeight + 6);
		field.x = rect.x;
		field.y = rect.y + (rect.height - field.height) / 2;
		parent.addChild(field);
		return field;
	}

	function picturePart(rect:Rectangle, inventory:Dynamic):Void {
		var tile = new Sprite();
		tile.mouseEnabled = false;
		tile.mouseChildren = false;
		art.addChild(tile);
		try {
			var grid:Dynamic = inventory == null ? null : Reflect.field(inventory, "mInventoryGridElements");
			var slot:MovieClip = grid == null ? null : cast grid[0];
			if (slot != null) {
				var frame = Frame.copy(slot);
				var slotBounds = Frame.bounds(slot);
				var painted = Frame.painted(slot, frame);
				if (frame != null && painted != null) {
					var bitmap = new openfl.display.Bitmap(frame);
					bitmap.smoothing = true;
					var scale = rect.height / Math.max(painted.width, painted.height);
					bitmap.scaleX = bitmap.scaleY = scale / Frame.SCALE;
					bitmap.x = rect.x - (painted.x - slotBounds.x) * scale;
					bitmap.y = rect.y - (painted.y - slotBounds.y) * scale;
					tile.addChild(bitmap);
				}
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not draw the weapon frame", error);
		}
		var back = new Sprite();
		var front = new Sprite();
		tile.addChild(back);
		tile.addChild(front);
		var h = rect.height;
		load(KeepEditor.LEGENDARY_BACKGROUND_SWF, KeepEditor.LEGENDARY_BACKGROUND, back,
			new Rectangle(rect.x + h * 0.08, rect.y + h * 0.08, h * 0.84, h * 0.84), true);
		var aesthetic = KeepEditor.legendaryOf(weapon);
		if (aesthetic != null && aesthetic.IconSwf != null && aesthetic.IconSwf != "")
			load(aesthetic.IconSwf, aesthetic.IconName, front, new Rectangle(rect.x + h * 0.12, rect.y + h * 0.12, h * 0.76, h * 0.76), false);
	}

	function load(swfPath:String, symbol:String, host:Sprite, rect:Rectangle, background:Bool):Void {
		var owner = loader;
		loader.getSwfAsset(DBFacade.buildFullDownloadPath(swfPath), function(asset:SwfAsset) {
			if (disposed || owner != loader)
				return;
			try {
				var clip:MovieClip = cast asset.instantiateRuntimeSymbol(symbol, []);
				if (clip == null)
					return;
				host.addChild(clip);
				if (background && clip.numChildren > 0) {
					KeepEditor.fitBy(clip, clip.getChildAt(0), rect);
				} else {
					clip.stop();
					NativeUI.fit(clip, rect);
				}
			} catch (error:Dynamic) {
				ErrorLog.report("Could not draw a picture in the keep some settings", error);
			}
		});
	}

	/** One modifier: its icon (with the dark border of the inventory tiles), its description and a tick box. */
	function modifierRow(i:Int, x:Float, y:Float, width:Float, height:Float):Void {
		var choice = choices[i];
		var row = new Sprite();
		row.x = x;
		row.y = y;
		row.graphics.beginFill(0x000000, 0.14);
		row.graphics.drawRoundRect(0, 0, width, height, 12, 12);
		row.graphics.endFill();
		row.buttonMode = true;
		row.mouseChildren = false;
		scroller.content.addChild(row);
		var iconSize = height - 8;
		var holder = new MovieClip();
		holder.x = 4;
		holder.y = 4;
		holder.scaleX = holder.scaleY = iconSize / 30;
		holder.filters = [new GlowFilter(0x1C1007, 1, 3, 3, 6, 1)];
		row.addChild(holder);
		loadIcon(choice.iconName, holder);
		var box = height * 0.52;
		var check = new Sprite();
		check.x = width - box - 10;
		check.y = (height - box) / 2;
		row.addChild(check);
		boxes[i] = check;
		boxSizes[i] = box;
		drawBox(i);
		var textX = 4 + iconSize + 10;
		// Legendary modifiers (no star levels) in light blue.
		paragraph(row, choice.description, new Rectangle(textX, 2, check.x - textX - 8, height - 4), 13, choice.legendary == 1 ? 0x8FD8FF : 0xFFFFFF);
		row.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) toggle(i));
	}

	function loadIcon(iconName:String, holder:MovieClip):Void {
		var owner = loader;
		loader.getSwfAsset(DBFacade.buildFullDownloadPath(MODIFIER_SWF), function(asset:SwfAsset) {
			if (disposed || owner != loader)
				return;
			try {
				var icon:MovieClip = cast asset.instantiateRuntimeSymbol(iconName, []);
				if (icon == null)
					return;
				icon.stop();
				holder.addChild(icon);
				NativeUI.fit(icon, new Rectangle(0.5, 0.5, 29, 29));
			} catch (error:Dynamic) {
				ErrorLog.report("Could not draw a modifier icon", error);
			}
		});
	}

	function selected(i:Int):Bool {
		return rule.preferred.indexOf(choices[i].key) >= 0;
	}

	/** A dark box with a gold rim; a green tick when the modifier is preferred. */
	function drawBox(i:Int):Void {
		var s = boxSizes[i];
		var g = boxes[i].graphics;
		g.clear();
		g.lineStyle(2, 0xFFD000);
		g.beginFill(0x1A0C02, 1);
		g.drawRoundRect(0, 0, s, s, 6, 6);
		g.endFill();
		if (!selected(i))
			return;
		g.lineStyle(s * 0.16, 0x2BE02B);
		g.moveTo(s * 0.2, s * 0.52);
		g.lineTo(s * 0.42, s * 0.74);
		g.lineTo(s * 0.8, s * 0.26);
	}

	function toggle(i:Int):Void {
		if (disposed || !editable())
			return;
		var key = choices[i].key;
		var at = rule.preferred.indexOf(key);
		if (at >= 0)
			rule.preferred.splice(at, 1);
		else
			rule.preferred.push(key);
		drawBox(i);
		// 3 needs an extra modifier: without one, the count goes back to 2.
		if (rule.minimum >= 3 && !rule.hasExtra())
			rule.minimum = 2;
		drawCount();
	}

	function clear(buttons:Array<UIButton>):Void {
		for (b in buttons) {
			if (b.root != null && b.root.parent != null)
				b.root.parent.removeChild(b.root);
			b.destroy();
		}
	}

	/** SELL (red when picked) / KEEP (green when picked) and OFF (red) / ON (green); the others grey. */
	function drawTop():Void {
		clear(topButtons);
		topButtons = [];
		if (disposed || sellRect == null)
			return;
		var caption = BUTTON_HEIGHT * 0.46;
		var sell = rule.action == KeepRule.SELL;
		var on = rule.all != "off";
		topButtons.push(Look.button(facade, art, "Sell", sellRect, function() pickAction(KeepRule.SELL), caption, null,
			sell ? Look.RED_BUTTON : Look.GREY_BUTTON));
		topButtons.push(Look.button(facade, art, "Keep", keepRect, function() pickAction(KeepRule.KEEP), caption, null,
			sell ? Look.GREY_BUTTON : Look.GREEN_BUTTON));
		topButtons.push(Look.button(facade, art, "Off", offRect, function() pickAll("off"), caption, null, on ? Look.GREY_BUTTON : Look.RED_BUTTON));
		topButtons.push(Look.button(facade, art, "On", onRect, function() pickAll("on"), caption, null, on ? Look.GREEN_BUTTON : Look.GREY_BUTTON));
	}

	function pickAction(value:String):Void {
		if (disposed || rule.action == value)
			return;
		rule.action = value;
		drawTop();
	}

	function pickAll(value:String):Void {
		if (disposed || rule.all == value)
			return;
		rule.all = value;
		drawTop();
		refresh();
	}

	/** Greys out and locks the keep some part while ALL is ON. */
	function refresh():Void {
		if (section == null)
			return;
		section.alpha = editable() ? 1 : 0.4;
		drawCount();
		drawApply();
	}

	/** "AUTO KEEP IF THE WEAPON CONTAINS AT LEAST N PREFERRED MODIFIERS (OTHERWISE AUTO SELL)"  [-] N [+] */
	function drawCount():Void {
		clear(countButtons);
		countButtons = [];
		for (part in countParts)
			if (part.parent != null)
				part.parent.removeChild(part);
		countParts = [];
		if (disposed || countArea == null)
			return;
		var h = COUNT_HEIGHT;
		var numberWidth = h * 1.2;
		var controlsWidth = h * 2 + numberWidth;
		var y = countArea.y + (countArea.height - h) / 2;
		// [-] N [+] left of APPLY FOR ALL WEAPONS (at the box's right end), the sentence in small text before them.
		var minusX = applyRect.x - 24 - controlsWidth;
		var n = rule.minimum;
		var sentence = "Auto keep if the weapon contains at least " + n + " preferred modifier" + (n == 1 ? "" : "s") + " (otherwise auto sell)";
		var warn = editable() && rule.needed() < n;
		if (warn && rule.preferred.length == 0)
			sentence = "No preferred modifiers selected: every weapon is kept";
		else if (warn)
			sentence = "Only " + rule.needed() + " of the selected modifiers can be on one weapon, so " + rule.needed() + " is enough to keep it";
		var textX = countArea.x + BOX_PAD;
		countParts.push(paragraph(section, sentence, new Rectangle(textX, countArea.y + 2, minusX - 16 - textX, countArea.height - 4), 12,
			warn ? 0xFFD21F : 0xFFFFFF));
		var palette = editable() ? Look.GREEN_BUTTON : Look.GREY_BUTTON;
		var big = h * 0.6;
		var top = rule.hasExtra() ? 3 : 2;
		var minus = Look.button(facade, section, "-", new Rectangle(minusX, y, h, h), function() setMinimum(rule.minimum - 1), big, null,
			rule.minimum <= 1 ? Look.GREY_BUTTON : palette);
		var plus = Look.button(facade, section, "+", new Rectangle(minusX + h + numberWidth, y, h, h), function() setMinimum(rule.minimum + 1), big,
			null, rule.minimum >= top ? Look.GREY_BUTTON : palette);
		countButtons = [minus, plus];
		var number = label(section, Std.string(n), 0, 0, big, 0xFFFFFF);
		// Centered on the digit's drawn pixels between - and + (font metrics leave uneven room around it).
		var cx = minusX + h + numberWidth / 2;
		var cy = y + h / 2;
		var ink = ModifierIcon.inkBounds(number);
		if (ink != null) {
			number.x = cx - ink.x - ink.width / 2;
			number.y = cy - ink.y - ink.height / 2;
		} else {
			number.x = cx - 2 - number.textWidth / 2;
			number.y = y + (h - number.height) / 2;
		}
		countParts.push(number);
		if (!editable())
			for (b in countButtons)
				if (b.root != null)
					b.root.mouseEnabled = false;
	}

	function setMinimum(value:Int):Void {
		if (disposed || !editable())
			return;
		if (value >= 3 && !rule.hasExtra()) {
			toast("Select at least 1 Extra Modifier to reach 3 in this setting. A weapon can only have 2 Main and 1 Extra modifier.");
			return;
		}
		var v = value < 1 ? 1 : value > 3 ? 3 : value;
		if (v == rule.minimum)
			return;
		rule.minimum = v;
		drawCount();
	}

	/** A dark rounded box with the brown rim of the settings' dividing lines, behind a group of controls. */
	function box(parent:Sprite, rect:Rectangle, light:Int = 0):Sprite {
		var b = new Sprite();
		b.mouseEnabled = false;
		b.x = rect.x;
		b.y = rect.y;
		b.graphics.lineStyle(2, 0x2A1505, 0.9);
		if (light == 1)
			b.graphics.beginFill(0xFFFFFF, 0.08);
		else
			b.graphics.beginFill(0x000000, 0.16);
		b.graphics.drawRoundRect(0, 0, rect.width, rect.height, 16, 16);
		b.graphics.endFill();
		parent.addChild(b);
		return b;
	}

	/** APPLY FOR ALL WEAPONS: blue, or grey and not clickable at all while ALL is ON. */
	function drawApply():Void {
		if (applyButton != null)
			clear([applyButton]);
		applyButton = null;
		if (disposed || applyRect == null)
			return;
		var on = editable();
		applyButton = Look.button(facade, art, "Apply for all weapons", applyRect, function() applyAll(), 11, null,
			on ? Look.BLUE_BUTTON : Look.GREY_BUTTON);
		if (!on && applyButton.root != null) {
			applyButton.root.mouseEnabled = false;
			applyButton.root.mouseChildren = false;
			applyButton.root.alpha = 0.55;
		}
	}

	/**
	 * Saves the preferred modifiers and the count of this popup for every weapon of the hero now. Each weapon
	 * keeps its own AUTO SELL / KEEP ALL choice; this popup stays open.
	 */
	function applyAll():Void {
		if (disposed || !editable())
			return;
		log.add("auto keep: preferred modifiers and count from " + weapon.Constant + " saved for all weapons: " + rule.describe());
		if (doneAll != null)
			doneAll(rule.copy());
		if (rule.preferred.length == 0) {
			toast("No preferred modifiers selected: this keeps every weapon. Saved for all weapons for " + heroName + ".");
			return;
		}
		var n = rule.needed();
		toast("Auto keep on " + n + " preferred modifier" + (n == 1 ? "" : "s") + " is saved for all weapons for " + heroName
			+ ". This doesn't turn off \"Auto keep / sell ALL\" automatically.");
	}

	var toastBox:Sprite;

	/** A short note over the popup for 5 seconds. */
	function toast(text:String):Void {
		if (toastBox != null && toastBox.parent != null)
			toastBox.parent.removeChild(toastBox);
		var inside = popup.inside();
		var width = Math.min(640, inside.width * 0.7);
		var b = new Sprite();
		b.mouseEnabled = false;
		b.mouseChildren = false;
		var words = Look.richText(b, [new Segment(text, 0xFFFFFF, filters)], new Rectangle(18, 12, width - 36, 80), 15);
		var height = words.y + words.height + 14;
		b.graphics.lineStyle(2, 0xFFD000);
		b.graphics.beginFill(0x1A0C02, 0.94);
		b.graphics.drawRoundRect(0, 0, width, height, 18, 18);
		b.graphics.endFill();
		b.x = inside.x + (inside.width - width) / 2;
		b.y = (countArea == null ? inside.y + inside.height / 2 : countArea.y) - height - 10;
		art.addChild(b);
		toastBox = b;
		var until = haxe.Timer.stamp() + TOAST_SECONDS;
		var tick:openfl.events.Event->Void = null;
		tick = function(_:openfl.events.Event) {
			if (haxe.Timer.stamp() < until && !disposed)
				return;
			b.removeEventListener(openfl.events.Event.ENTER_FRAME, tick);
			if (b.parent != null)
				b.parent.removeChild(b);
		};
		b.addEventListener(openfl.events.Event.ENTER_FRAME, tick);
	}

	function save():Void {
		if (disposed)
			return;
		log.add("auto keep: EDIT for " + weapon.Constant + " set to " + rule.describe() + " (saved with the settings' SAVE)");
		var r = rule.copy();
		var callback = done;
		dispose();
		if (callback != null)
			callback(r);
	}

	/** Closes the popup too (when the settings popup under it goes away). */
	public function close():Void {
		var p = popup;
		dispose();
		if (p != null && p.open())
			p.close();
	}

	public function dispose():Void {
		if (disposed)
			return;
		disposed = true;
		try {
			clear(topButtons);
			clear(countButtons);
			if (applyButton != null)
				clear([applyButton]);
			applyButton = null;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not clear the keep some buttons", error);
		}
		topButtons = [];
		countButtons = [];
		if (loader != null)
			loader.destroy();
		loader = null;
		if (scroller != null)
			scroller.dispose();
		scroller = null;
	}
}
