package mods.chest_hunter;

import brain.uI.UIButton;
import facade.DBFacade;
import openfl.display.MovieClip;
import openfl.filters.BitmapFilter;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import uI.popup.DBUIOneButtonPopup;
import uI.popup.DBUIPopup;
import uI.popup.DBUITwoButtonPopup;

/**
 * A native game popup (the same frame, ribbon and buttons as the game's Abandon Chest popup). The game
 * loads its art first; once it is on screen, onReady fills it with the mod's title and content.
 */
class Popup {
	public var popup(default, null):DBUIPopup;
	public var art(default, null):MovieClip;
	public var title(default, null):TextField;
	public var message(default, null):TextField;
	public var left(default, null):UIButton;
	public var right(default, null):UIButton;
	public var center(default, null):UIButton;

	var onReady:Popup->Void;
	var compactArea:Rectangle;
	var ready = false;
	var closed = false;

	function new(popup:DBUIPopup, onReady:Popup->Void) {
		this.popup = popup;
		this.onReady = onReady;
	}

	public static function two(facade:DBFacade, layer:String, leftText:String, leftCallback:Void->Void, rightText:String, rightCallback:Void->Void,
			onReady:Popup->Void):Popup {
		var native = new DBUITwoButtonPopup(facade, layer, "", "", leftText, leftCallback, rightText, rightCallback, false, null);
		return new Popup(native, onReady);
	}

	public static function one(facade:DBFacade, layer:String, buttonText:String, callback:Void->Void, onReady:Popup->Void):Popup {
		var native = new DBUIOneButtonPopup(facade, layer, "", "", buttonText, callback, false, null);
		return new Popup(native, onReady);
	}

	/** A popup without buttons (the game's loading popup), for progress messages. */
	public static function plain(facade:DBFacade, text:String, onReady:Popup->Void):Popup {
		var native = new DBUIPopup(facade, "", "", text, false, true, null, true);
		return new Popup(native, onReady);
	}

	/** True while the game still shows this popup: its root is still attached (destroy removes it). */
	public function open():Bool {
		if (closed || popup == null)
			return false;
		var root = popup.root;
		return root != null && root.parent != null;
	}

	/** Called every frame until the popup's art has loaded; then decorates it once. */
	public function frame():Void {
		if (ready || !open())
			return;
		art = cast Reflect.field(popup, "mPopup");
		if (art == null)
			return;
		ready = true;
		title = cast art.getChildByName("title_label");
		message = cast art.getChildByName("message_label");
		left = cast Reflect.field(popup, "mLeftButton");
		right = cast Reflect.field(popup, "mRightButton");
		center = cast Reflect.field(popup, "mCenterButton");
		if (title != null)
			Look.useFont(title);
		try {
			if (onReady != null)
				onReady(this);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not fill a popup", error);
		}
	}

	public function isReady():Bool {
		return ready && open();
	}

	public function close():Void {
		if (closed)
			return;
		closed = true;
		if (popup == null)
			return;
		var root = popup.root;
		// destroy() ignores a popup the game already closed, so it is always safe to call.
		try
			popup.destroy()
		catch (error:Dynamic)
			ErrorLog.report("Could not close a popup", error);
		// Whatever happened above, nothing of it may stay on screen.
		try {
			if (root != null && root.parent != null) {
				root.visible = false;
				root.parent.removeChild(root);
				ErrorLog.report("A popup was still on screen after closing; removed it", "");
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not remove a popup from the screen", error);
		}
		popup = null;
	}

	/** Replaces the title with "Chest Hunter - <action> more": action in its color with a yellow glow. */
	/** rest is required: DRH's script compiler mishandles optional String arguments (fixed after DRH 20). */
	public function setTitle(action:String, actionColor:Int, rest:String):Void {
		if (title == null)
			return;
		var yellow = title.textColor;
		var plain:Array<BitmapFilter> = title.filters == null ? [] : title.filters;
		var glowing = plain.copy();
		glowing.push(Look.yellowGlow(yellow));
		var segments:Array<Segment> = [
			new Segment("Chest Hunter - ", yellow, plain),
			new Segment(action, actionColor, glowing)
		];
		if (rest != "")
			segments.push(new Segment(rest, yellow, plain));
		var size:Float = title.defaultTextFormat.size == null ? 30 : cast(title.defaultTextFormat.size, Float);
		var rect = title.getBounds(art);
		title.visible = false;
		Look.richText(art, segments, rect, size, false);
	}

	/**
	 * Makes the popup shorter (only its height) for a short message: the frame is nine-sliced like
	 * Loot Manager's countdown box, so the metal corners and edges keep their size and only the middle
	 * shrinks. The buttons move up with the bottom edge and the popup stays centered on screen. Returns
	 * the message area of the given height. Done once; later calls return the same area.
	 */
	public function compact(contentHeight:Float):Rectangle {
		return fit(contentHeight, false);
	}

	/**
	 * Sets the popup's height for a message area of contentHeight: shorter (compact) or, with grow, also
	 * taller, never beyond what fits on the screen. Returns the message area actually available. Done once;
	 * later calls return the same area.
	 */
	public function fit(contentHeight:Float, grow:Bool):Rectangle {
		if (compactArea != null)
			return compactArea;
		var area = contentArea();
		if (art == null || art.numChildren == 0)
			return area;
		try {
			var frame = art.getChildAt(0);
			var before = frame.getBounds(art);
			// Room under the message: the buttons and their margin, or the side margin when there are none.
			var buttonTop = before.bottom;
			for (b in [left, right, center]) {
				if (b != null && b.root != null && b.root.visible)
					buttonTop = Math.min(buttonTop, b.root.getBounds(art).y);
			}
			var below = buttonTop < before.bottom ? before.bottom - buttonTop + 12 : area.x - before.x;
			var above = area.y - before.y;
			var wanted = above + contentHeight + below;
			if (grow && art.stage != null) {
				// The tallest frame that still fits on the screen, ribbon included.
				var onScreen = frame.getBounds(art.stage).height / before.height;
				var ribbon = Math.max(0, before.y - art.getBounds(art).y);
				var tallest = art.stage.stageHeight * 0.94 / onScreen - ribbon;
				if (wanted > tallest)
					wanted = tallest;
			}
			if (wanted >= before.height && !grow) {
				compactArea = new Rectangle(area.x, area.y, area.width, Math.min(contentHeight, area.height));
				return compactArea;
			}
			var own = frame.getBounds(frame);
			var inset = Math.min(own.width, own.height) * 0.2;
			frame.scale9Grid = new Rectangle(own.x + inset, own.y + inset, own.width - inset * 2, own.height - inset * 2);
			frame.height = wanted;
			var after = frame.getBounds(art);
			frame.y = frame.y + (before.y - after.y);
			var delta = before.height - wanted;
			for (b in [left, right, center]) {
				if (b != null && b.root != null)
					b.root.y = b.root.y - delta;
			}
			// Same screen center as before: move the whole popup by half of the change.
			art.y = art.y + delta * art.scaleY / 2;
			compactArea = new Rectangle(area.x, area.y, area.width, wanted - above - below);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not change the popup height", error);
			compactArea = area;
		}
		return compactArea;
	}

	/**
	 * Makes the frame wider (nine-sliced, centered as before) so its inside is at least this wide, never
	 * wider than the screen. The ribbon and buttons stay centered.
	 */
	public function widen(insideWidth:Float):Void {
		if (art == null || art.numChildren == 0)
			return;
		try {
			var frame = art.getChildAt(0);
			var before = frame.getBounds(art);
			var wanted = insideWidth / 0.86;
			if (art.stage != null) {
				var onScreen = frame.getBounds(art.stage).width / before.width;
				var widest = art.stage.stageWidth * 0.96 / onScreen;
				if (wanted > widest)
					wanted = widest;
			}
			if (wanted <= before.width)
				return;
			var own = frame.getBounds(frame);
			var inset = Math.min(own.width, own.height) * 0.2;
			frame.scale9Grid = new Rectangle(own.x + inset, own.y + inset, own.width - inset * 2, own.height - inset * 2);
			frame.width = wanted;
			var after = frame.getBounds(art);
			frame.x = frame.x + (before.x + before.width / 2) - (after.x + after.width / 2);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not make the popup wider", error);
		}
	}

	/** The inside of the popup's frame (a margin from its edges), in the popup's own space. */
	public function inside():Rectangle {
		if (art == null || art.numChildren == 0)
			return contentArea();
		var b = art.getChildAt(0).getBounds(art);
		var margin = b.width * 0.07;
		return new Rectangle(b.x + margin, b.y + margin, b.width - margin * 2, b.height - margin * 2);
	}

	/** The message area of the popup, in the popup's own space. The native message is hidden. */
	public function contentArea():Rectangle {
		if (message == null)
			return new Rectangle(-250, -120, 500, 240);
		message.visible = false;
		return message.getBounds(art);
	}

	public function messageSize():Float {
		if (message == null || message.defaultTextFormat.size == null)
			return 26;
		return cast(message.defaultTextFormat.size, Float);
	}

	public function messageColor():Int {
		return message == null ? 0xFFFFFF : message.textColor;
	}

	public function messageFilters():Array<BitmapFilter> {
		return message == null || message.filters == null ? [] : message.filters;
	}

	/**
	 * Puts the action button (green) on the left and CANCEL on the right, by swapping the two native
	 * buttons' places, and links them left-right for the controller.
	 */
	public function swapButtons():Void {
		if (left == null || right == null || left.root == null || right.root == null)
			return;
		var x = left.root.x;
		left.root.x = right.root.x;
		right.root.x = x;
		try {
			left.clearLeftNavigation();
			left.clearRightNavigation();
			right.clearLeftNavigation();
			right.clearRightNavigation();
			var leftIsLeft = left.root.x < right.root.x;
			if (leftIsLeft) {
				left.rightNavigation = right;
				right.leftNavigation = left;
			} else {
				right.rightNavigation = left;
				left.leftNavigation = right;
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not link the popup buttons for the controller", error);
		}
	}

	public static function setButtonText(button:UIButton, text:String):Void {
		if (button == null || button.label == null)
			return;
		brain.utils.TextUtil.setText(button.label, text);
	}
}
