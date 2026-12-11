package mods.chest_hunter;

import account.ItemInfo;
import account.StackableInfo;
import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.SwfAsset;
import facade.DBFacade;
import openfl.display.DisplayObject;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import uI.inventory.UIInventoryItem;

/**
 * The tiles of what the chests gave, inside the result popup, filled from the top left. Weapons are the game's
 * own inventory tiles (icon, rarity background, the game's weapon pop-up on hover) with Ascension Helper's level
 * star and modifier icons (each with its own pop-up). Items look like their inventory tile with the amount
 * gained, and show their name and description in the mod's own pop-up on hover. When the tiles do not fit, the
 * list scrolls (mouse wheel or the gold handle), with Ascension Helper's scroll bar.
 *
 * At most 100 tiles are shown at once: longer results get pages, changed with the arrows under the list or by
 * swiping (dragging) left or right over it. The tiles of the page left are destroyed, so a run of 1000+ chests
 * never has more than 100 tiles with their pictures and tooltips alive.
 */
class Results {
	/** Tile size in the popup's own space (the whole grid slot, its see-through edge included). */
	public static inline var TILE = 92.;

	/** Room kept on the right for the scroll bar. */
	public static inline var BAR = 30.;

	/** Most tiles on one page. */
	public static inline var PAGE = 100;

	/** A drag at least this long (in the popup's space) turns the page. */
	static inline var SWIPE = 60.;

	var facade:DBFacade;
	var cells:Array<UIInventoryItem> = [];
	var strips:Array<TileModifiers> = [];
	var ui:NativeUI;
	var tip:Tip;
	var loader:AssetLoadingComponent;
	var disposed = false;

	var viewport:Sprite;
	var content:Sprite;
	var track:Sprite;
	var thumb:Sprite;
	var view:Rectangle;
	var contentHeight = 0.;
	var offset = 0.;
	var dragging = false;
	var grabOffset = 0.;
	var dragStage:openfl.display.Stage;

	// Layout, measured from the inventory's grid slot by prepare().
	var swf:SwfAsset;
	var frame:openfl.display.BitmapData;
	var slotBounds:Rectangle;
	/** The painted part of the slot's frame, in the slot's own space. */
	var visible:Rectangle;
	var scale = 1.;
	var cellWidth = TILE;
	var cellHeight = TILE;
	var gap = 4.;

	// Pages.
	var all:Array<Loot> = [];
	var page = 0;
	var pages = 1;
	var invSlot:Dynamic;
	var tooltipClass:Dynamic;
	var cols = 1;
	var left = 0.;
	var pageLabel:TextField;
	var pageCenter = 0.0;
	var prevButton:Sprite;
	var nextButton:Sprite;
	var swipeX = 0.;
	var swipeStage:openfl.display.Stage;

	public function new(facade:DBFacade) {
		this.facade = facade;
	}

	/** Reads the inventory's slot art and works out the tile layout. False when it is not available. */
	public function prepare(inventory:Dynamic):Bool {
		swf = inventory == null ? null : cast Reflect.field(inventory, "mSwfAsset");
		var grid:Dynamic = inventory == null ? null : Reflect.field(inventory, "mInventoryGridElements");
		var slot:MovieClip = grid == null ? null : cast grid[0];
		if (swf == null || slot == null)
			return false;
		slotBounds = Frame.bounds(slot);
		if (slotBounds.width <= 0 || slotBounds.height <= 0)
			return false;
		frame = Frame.copy(slot);
		visible = Frame.painted(slot, frame);
		// Every tile's painted frame is the same size, whatever the inventory tab showed.
		scale = TILE / visible.width;
		cellWidth = TILE;
		cellHeight = visible.height * scale;
		gap = TILE * 0.09;
		return true;
	}

	/** Room above the first row for the level stars, which stick out of the tile's top edge. */
	public function topRoom():Float {
		return cellHeight * 0.14;
	}

	/** Room under the last row for the "x3" counts, which stick out of the tile's bottom edge. */
	public function bottomRoom():Float {
		return cellHeight * 0.18;
	}

	public function columns(width:Float):Int {
		var c = Math.floor((width + gap) / (cellWidth + gap));
		return c < 1 ? 1 : c;
	}

	/** Width a row of this many tiles needs (scroll bar room included, so a scrolling list keeps them). */
	public function neededWidth(cols:Int):Float {
		return cols * cellWidth + (cols - 1) * gap + BAR;
	}

	/** Height of the page bar under the tiles (only when there is more than one page). */
	public function pageBarHeight(count:Int):Float {
		return count > PAGE ? cellHeight * 0.5 : 0;
	}

	/** Height one page of tiles needs in an area this wide (without a scroll bar), stars and page bar included. */
	public function gridHeight(count:Int, width:Float):Float {
		if (count <= 0)
			return 0;
		var shown = count > PAGE ? PAGE : count;
		var rows = Math.ceil(shown / columns(width));
		return topRoom() + rows * cellHeight + (rows - 1) * gap + bottomRoom() + pageBarHeight(count);
	}

	public function build(parent:Sprite, area:Rectangle, loot:Array<Loot>):Void {
		if (swf == null || loot.length == 0)
			return;
		ui = new NativeUI(swf, facade);
		all = loot;
		pages = Std.int(Math.ceil(loot.length / PAGE));
		var bar = pageBarHeight(loot.length);
		view = new Rectangle(area.x, area.y, area.width, Math.max(cellHeight, area.height - bar));
		viewport = new Sprite();
		viewport.x = view.x;
		viewport.y = view.y;
		// An invisible fill so the mouse wheel and swipes work anywhere in the list, not only over tiles.
		viewport.graphics.beginFill(0, 0.01);
		viewport.graphics.drawRect(0, 0, view.width, view.height);
		viewport.graphics.endFill();
		viewport.scrollRect = new Rectangle(0, 0, view.width, view.height);
		parent.addChild(viewport);
		content = new Sprite();
		viewport.addChild(content);
		// The scroll bar takes room only when some row of a full page does not fit.
		var shown = loot.length > PAGE ? PAGE : loot.length;
		var scrolling = gridHeight(shown, view.width) > view.height + 1;
		var usable = scrolling ? view.width - BAR : view.width;
		cols = columns(usable);
		// The block of full rows is centered; a last, shorter row starts at the left under it.
		var used = Math.min(shown, cols);
		left = (usable - (used * cellWidth + (used - 1) * gap)) / 2;
		tip = new Tip(parent, area);
		loader = new AssetLoadingComponent(facade);
		invSlot = swf.getClass("inv_slot");
		tooltipClass = swf.getClass("DR_weapon_tooltip");
		if (scrolling)
			scrollBar(parent);
		viewport.addEventListener(MouseEvent.MOUSE_WHEEL, wheel);
		if (pages > 1) {
			pageBar(parent, new Rectangle(area.x, view.bottom, area.width, bar));
			// Capture phase: the tiles stop their own mouse-down events.
			viewport.addEventListener(MouseEvent.MOUSE_DOWN, swipeStart, true);
		}
		showPage(0);
		parent.setChildIndex(tip.root, parent.numChildren - 1);
	}

	/** Shows page `index`: the tiles of the page before are destroyed first. */
	function showPage(index:Int):Void {
		if (disposed || content == null)
			return;
		page = index < 0 ? 0 : (index >= pages ? pages - 1 : index);
		clearTiles();
		while (content.numChildren > 0)
			content.removeChildAt(0);
		var first = page * PAGE;
		var last = first + PAGE > all.length ? all.length : first + PAGE;
		for (i in first...last) {
			var n = i - first;
			var x = left + (n % cols) * (cellWidth + gap);
			var y = topRoom() + Std.int(n / cols) * (cellHeight + gap);
			try
				tileFor(content, all[i], x, y, invSlot, tooltipClass)
			catch (error:Dynamic)
				ErrorLog.report("Could not show a result tile", error);
		}
		var rows = Math.ceil((last - first) / cols);
		contentHeight = topRoom() + rows * cellHeight + (rows - 1) * gap + bottomRoom();
		scroll(0);
		if (pageLabel != null) {
			pageLabel.text = "PAGE " + (page + 1) + " / " + pages;
			// Placed by the text's real width: the field's own centering does not work with the game's font.
			pageLabel.width = pageLabel.textWidth + 8;
			pageLabel.x = pageCenter - pageLabel.textWidth / 2 - 2;
		}
		if (prevButton != null)
			prevButton.alpha = page > 0 ? 1 : 0.35;
		if (nextButton != null)
			nextButton.alpha = page < pages - 1 ? 1 : 0.35;
	}

	/** Destroys the tiles shown now (their game tiles, tooltips and modifier strips). */
	function clearTiles():Void {
		for (s in strips)
			safely(function() s.dispose());
		strips = [];
		for (c in cells)
			safely(function() c.destroy());
		cells = [];
		if (tip != null)
			tip.hide();
	}

	/** Gold arrows and "PAGE 2 / 11" under the list. */
	function pageBar(parent:Sprite, area:Rectangle):Void {
		var size = Std.int(Math.max(12, area.height * 0.5));
		pageLabel = new TextField();
		pageLabel.defaultTextFormat = new openfl.text.TextFormat(Look.font, size, 0xFFFFFF, true);
		pageLabel.embedFonts = Look.embedded;
		pageLabel.selectable = false;
		pageLabel.mouseEnabled = false;
		pageLabel.filters = [Look.outline()];
		pageLabel.height = size * 1.5;
		pageCenter = area.x + area.width / 2;
		pageLabel.y = area.y + (area.height - pageLabel.height) / 2 + 2;
		parent.addChild(pageLabel);
		prevButton = arrowButton(parent, area.x + area.height * 1.2, area.y + area.height / 2, area.height * 0.38, false);
		nextButton = arrowButton(parent, area.right - area.height * 1.2, area.y + area.height / 2, area.height * 0.38, true);
	}

	function arrowButton(parent:Sprite, x:Float, y:Float, half:Float, forward:Bool):Sprite {
		var button = new Sprite();
		button.x = x;
		button.y = y;
		button.buttonMode = true;
		// A bigger, invisible hit area around the arrow.
		button.graphics.beginFill(0, 0.01);
		button.graphics.drawRect(-half * 2, -half * 1.5, half * 4, half * 3);
		button.graphics.endFill();
		button.graphics.lineStyle(1.5, 0x130A02);
		button.graphics.beginFill(0xFFC600);
		var dir = forward ? 1 : -1;
		button.graphics.moveTo(-half * 0.7 * dir, -half);
		button.graphics.lineTo(half * 0.9 * dir, 0);
		button.graphics.lineTo(-half * 0.7 * dir, half);
		button.graphics.lineTo(-half * 0.7 * dir, -half);
		button.graphics.endFill();
		button.addEventListener(MouseEvent.CLICK, function(e:MouseEvent) {
			e.stopImmediatePropagation();
			turn(forward ? 1 : -1);
		});
		parent.addChild(button);
		return button;
	}

	function turn(step:Int):Void {
		var next = page + step;
		if (next < 0 || next >= pages)
			return;
		showPage(next);
	}

	function swipeStart(e:MouseEvent):Void {
		swipeX = e.stageX;
		swipeEnd(null);
		swipeStage = viewport == null ? null : viewport.stage;
		if (swipeStage != null)
			swipeStage.addEventListener(MouseEvent.MOUSE_UP, swipeUp);
	}

	function swipeUp(e:MouseEvent):Void {
		var moved = e.stageX - swipeX;
		swipeEnd(null);
		// The drag length in the popup's space, whatever the screen scale.
		var factor = viewport == null ? 1 : Math.max(0.0001, viewport.transform.concatenatedMatrix.a);
		if (Math.abs(moved / factor) >= SWIPE)
			turn(moved < 0 ? 1 : -1);
	}

	function swipeEnd(_:Event):Void {
		if (swipeStage != null)
			swipeStage.removeEventListener(MouseEvent.MOUSE_UP, swipeUp);
		swipeStage = null;
	}

	function wheel(e:MouseEvent):Void {
		e.stopImmediatePropagation();
		scroll(offset - e.delta * (cellHeight + gap) * 0.35);
	}

	function maximum():Float {
		return view == null ? 0 : Math.max(0, contentHeight - view.height);
	}

	function scroll(value:Float):Void {
		offset = Math.max(0, Math.min(value, maximum()));
		if (content != null)
			content.y = -offset;
		if (tip != null)
			tip.hide();
		drawThumb();
	}

	/** Ascension Helper's scroll bar: a slim dark track, gold arrows and a gold handle. */
	function scrollBar(parent:Sprite):Void {
		var height = view.height - 24;
		track = new Sprite();
		parent.addChild(track);
		track.x = view.right - BAR / 2 - 2.5;
		track.y = view.y + 12;
		track.graphics.lineStyle(1, 0x130A02);
		track.graphics.beginFill(0x241003, 1);
		track.graphics.drawRoundRect(0, 0, 5, height, 3, 3);
		track.graphics.endFill();
		for (bottom in [false, true]) {
			var arrow = new Sprite();
			parent.addChild(arrow);
			arrow.x = track.x + 2.5;
			arrow.y = bottom ? track.y + height + 3 : track.y - 9;
			arrow.graphics.lineStyle(1.5, 0x130A02);
			arrow.graphics.beginFill(0xFFC600);
			arrow.graphics.moveTo(-5, bottom ? 0 : 6);
			arrow.graphics.lineTo(5, bottom ? 0 : 6);
			arrow.graphics.lineTo(0, bottom ? 6 : 0);
			arrow.graphics.lineTo(-5, bottom ? 0 : 6);
			arrow.graphics.endFill();
			arrow.mouseEnabled = false;
		}
		thumb = new Sprite();
		track.addChild(thumb);
		thumb.buttonMode = true;
		thumb.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent) {
			e.stopImmediatePropagation();
			dragging = true;
			var grab = track.globalToLocal(new openfl.geom.Point(e.stageX, e.stageY));
			grabOffset = grab.y - thumb.y;
			dragStage = track.stage;
			if (dragStage != null) {
				dragStage.addEventListener(MouseEvent.MOUSE_MOVE, move);
				dragStage.addEventListener(MouseEvent.MOUSE_UP, end);
				dragStage.addEventListener(Event.DEACTIVATE, end);
			}
		});
		track.addEventListener(MouseEvent.MOUSE_WHEEL, wheel);
		drawThumb();
	}

	function drawThumb():Void {
		if (thumb == null || view == null)
			return;
		var height = view.height - 24;
		var thumbHeight = 26.;
		thumb.graphics.clear();
		thumb.graphics.lineStyle(1.5, 0x130A02);
		thumb.graphics.beginFill(0xFFD000, 1);
		thumb.graphics.drawRoundRect(-3.5, 0, 12, thumbHeight, 12, 12);
		thumb.graphics.endFill();
		var max = maximum();
		thumb.y = max <= 0 ? 0 : offset / max * (height - thumbHeight);
	}

	function move(e:MouseEvent):Void {
		if (!dragging || track == null)
			return;
		var point = track.globalToLocal(new openfl.geom.Point(e.stageX, e.stageY));
		scroll((point.y - grabOffset) / Math.max(1, view.height - 24 - 26) * maximum());
	}

	function end(_:Event):Void {
		dragging = false;
		if (dragStage != null) {
			dragStage.removeEventListener(MouseEvent.MOUSE_MOVE, move);
			dragStage.removeEventListener(MouseEvent.MOUSE_UP, end);
			dragStage.removeEventListener(Event.DEACTIVATE, end);
		}
		dragStage = null;
	}

	/** One tile whose painted frame starts at x, y. */
	function tileFor(parent:Sprite, loot:Loot, x:Float, y:Float, invSlot:Dynamic, tooltip:Dynamic):Void {
		var holder = new MovieClip();
		parent.addChild(holder);
		if (frame != null) {
			var art = new openfl.display.Bitmap(frame);
			art.smoothing = true;
			art.scaleX = art.scaleY = 1 / Frame.SCALE;
			art.x = slotBounds.x;
			art.y = slotBounds.y;
			holder.addChild(art);
		}
		holder.scaleX = holder.scaleY = scale;
		holder.x = x - visible.x * scale;
		holder.y = y - visible.y * scale;
		var cell = new UIInventoryItem(facade, holder, invSlot, tooltip, function(_:account.InventoryBaseInfo) {});
		cells.push(cell);
		cell.draggable = false;
		// No dragging out of the result list.
		cell.root.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent) {
			e.stopImmediatePropagation();
		}, true, 1000);
		cell.root.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent) {
			e.stopImmediatePropagation();
		}, false, 1000);
		var inv = ChestLog.inventory(facade);
		if (loot.isWeapon()) {
			var raw:Dynamic = inv == null ? null : inv.items.itemFor(loot.weaponId);
			var item:ItemInfo = Std.isOfType(raw, ItemInfo) ? raw : null;
			// The copy kept when the chest opened, when the inventory does not have it (yet) or lost its data.
			if ((item == null || item.gmWeaponItem == null) && loot.item != null)
				item = loot.item;
			if (item == null) {
				ErrorLog.info("result tile: weapon " + loot.weaponId + " is not in the inventory");
				return;
			}
			cell.info = item;
			cell.equippable = 1;
			decorate(cell, item);
			if (loot.sold == 1) {
				// A sold weapon is not new in the inventory: no NEW over it.
				var fresh = cell.root.getChildByName("new_label");
				if (fresh != null)
					fresh.visible = false;
				soldMark(parent, x, y);
			}
		} else {
			var raw:Dynamic = inv == null || loot.stackableId <= 0 ? null : inv.getStackableByStackId(loot.stackableId);
			var stack:StackableInfo = Std.isOfType(raw, StackableInfo) ? raw : null;
			if (stack != null)
				cell.info = stack;
			else
				icon(cell, loot, holder);
			cell.equippable = 1;
			// The amount these chests gave, not the amount owned.
			// "NEW" on power-ups only repeats what the inventory shows, and it ran into the counts of the row above.
			var fresh = cell.root.getChildByName("new_label");
			if (fresh != null)
				fresh.visible = false;
			var label:TextField = cast cell.root.getChildByName("number_label");
			if (label != null) {
				brain.utils.TextUtil.setText(label, "x" + loot.count);
				label.visible = true;
			}
			var target:DisplayObject = holder;
			cell.root.addEventListener(MouseEvent.MOUSE_OVER, function(_) {
				if (tip != null)
					tip.show(target, loot.name, loot.description, loot.extra);
			});
			cell.root.addEventListener(MouseEvent.MOUSE_OUT, function(_) {
				if (tip != null)
					tip.hide();
			});
		}
	}

	/** Ascension Helper's weapon details: the level star at the top right and the modifier icons at the bottom. */
	function decorate(cell:UIInventoryItem, item:ItemInfo):Void {
		var owner:MovieClip = cell.root;
		var iconClip:MovieClip = cast Reflect.field(cell, "mIcon");
		var bounds = iconBounds(iconClip, owner);
		var host = new Sprite();
		owner.addChild(host);
		if (item.gmWeaponItem == null)
			return;
		strips.push(new TileModifiers(facade, host, item, bounds, function(_:String) {}, true));
		var badge = ui.star(host);
		NativeUI.setLevel(badge, Std.string(item.requiredLevel));
		NativeUI.fit(badge,
			new Rectangle(bounds.x + bounds.width * 0.76, bounds.y + 0.5 - bounds.height * 0.44 * 0.45, bounds.width * 0.44, bounds.height * 0.44));
	}

	static function iconBounds(icon:MovieClip, owner:MovieClip):Rectangle {
		if (icon == null)
			return new Rectangle(-36, -36, 72, 72);
		var a = owner.globalToLocal(icon.localToGlobal(new openfl.geom.Point(-36, -36)));
		var b = owner.globalToLocal(icon.localToGlobal(new openfl.geom.Point(36, 36)));
		return new Rectangle(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y));
	}

	/** An item the inventory does not list (a pet): its own icon in the tile. */
	function icon(cell:UIInventoryItem, loot:Loot, tile:MovieClip):Void {
		var holder:MovieClip = cast Reflect.field(cell, "mIcon");
		if (holder == null || loot.iconSwf == "")
			return;
		var owner = loader;
		var glowing = loot.glow >= 0;
		loader.getSwfAsset(DBFacade.buildFullDownloadPath(loot.iconSwf), function(asset:SwfAsset) {
			if (disposed || owner != loader)
				return;
			var clip:MovieClip = cast asset.instantiateRuntimeSymbol(loot.iconName, []);
			if (clip == null)
				return;
			clip.stop();
			if (glowing) {
				// A key: centered in the frame, bigger, glowing in its chest type's color.
				tile.addChild(clip);
				// Sized and centered by its drawn pixels (the symbol's own box has empty room around the key).
				var size = Math.min(visible.width, visible.height) * 0.6;
				fitPainted(clip,
					new Rectangle(visible.x + (visible.width - size) / 2, visible.y + (visible.height - size) / 2, size, size));
				clip.filters = [new openfl.filters.GlowFilter(loot.glow, 1, 16, 16, 3, 2)];
				// The count stays on top of the picture.
				var count = cell.root.getChildByName("number_label");
				if (count != null && cell.root.parent == tile)
					tile.setChildIndex(cell.root, tile.numChildren - 1);
				return;
			}
			holder.addChild(clip);
			// Gems: about half the tile, centered by their drawn pixels; other pictures fill the icon space.
			if (loot.isGem())
				fitPainted(clip, new Rectangle(-19, -19, 38, 38));
			else
				NativeUI.fit(clip, new Rectangle(-36, -36, 72, 72));
		});
	}

	/** Scales and centers a picture in the rectangle by its drawn (non-transparent) pixels, keeping its shape. */
	static function fitPainted(clip:MovieClip, rect:Rectangle):Void {
		clip.scaleX = clip.scaleY = 1;
		clip.x = clip.y = 0;
		var painted:Rectangle = null;
		try {
			var b = clip.getBounds(clip);
			if (b.width > 0 && b.height > 0) {
				var scale = 2.;
				var data = new openfl.display.BitmapData(Math.ceil(b.width * scale) + 2, Math.ceil(b.height * scale) + 2, true, 0);
				var m = new openfl.geom.Matrix();
				m.scale(scale, scale);
				m.translate(-b.x * scale + 1, -b.y * scale + 1);
				data.draw(clip, m);
				var c = data.getColorBoundsRect(0xFF000000, 0x00000000, false);
				data.dispose();
				if (c != null && c.width > 0 && c.height > 0)
					painted = new Rectangle(b.x + (c.x - 1) / scale, b.y + (c.y - 1) / scale, c.width / scale, c.height / scale);
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not measure an item picture", error);
		}
		if (painted == null) {
			NativeUI.fit(clip, rect);
			return;
		}
		var s = Math.min(rect.width / painted.width, rect.height / painted.height);
		clip.scaleX = clip.scaleY = s;
		clip.x = rect.x + (rect.width - painted.width * s) / 2 - painted.x * s;
		clip.y = rect.y + (rect.height - painted.height * s) / 2 - painted.y * s;
	}

	/** Sold by the auto keep / sell settings: the tile darkened, with SOLD in red across it. */
	function soldMark(parent:Sprite, x:Float, y:Float):Void {
		var mark = new Sprite();
		mark.mouseEnabled = false;
		mark.mouseChildren = false;
		mark.x = x;
		mark.y = y;
		mark.graphics.beginFill(0x000000, 0.5);
		mark.graphics.drawRoundRect(0, 0, cellWidth, cellHeight, 14, 14);
		mark.graphics.endFill();
		var label = new TextField();
		var size = Std.int(cellWidth * 0.26);
		label.defaultTextFormat = new openfl.text.TextFormat(Look.font, size, 0xFF3B3B, true);
		label.embedFonts = Look.embedded;
		label.selectable = false;
		label.mouseEnabled = false;
		label.autoSize = "none";
		label.width = cellWidth * 2;
		label.text = "SOLD";
		label.width = label.textWidth + size * 0.6 + 8;
		label.height = label.textHeight + size * 0.3 + 6;
		label.filters = [Look.outline()];
		// Centered on the letters' drawn pixels (the field's own box is wider than the word on the right).
		var ink = ModifierIcon.inkBounds(label);
		if (ink != null) {
			label.x = (cellWidth - ink.width) / 2 - ink.x;
			label.y = (cellHeight - ink.height) / 2 - ink.y;
		} else {
			label.x = (cellWidth - label.width) / 2;
			label.y = (cellHeight - label.height) / 2;
		}
		mark.addChild(label);
		parent.addChild(mark);
	}

	public function dispose():Void {
		disposed = true;
		end(null);
		swipeEnd(null);
		clearTiles();
		all = [];
		if (tip != null)
			tip.dispose();
		tip = null;
		if (loader != null)
			loader.destroy();
		loader = null;
		if (ui != null)
			ui.dispose();
		ui = null;
	}

	static function safely(step:Void->Void):Void {
		try
			step()
		catch (error:Dynamic)
			ErrorLog.report("Could not clear a result tile", error);
	}
}
