package mods.chest_hunter;

import brain.uI.UIButton;
import facade.DBFacade;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.filters.BitmapFilter;
import openfl.filters.GlowFilter;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;

/** The mod's controls in the game's look: native fonts, green buttons and colored text. */
class Look {
	/** The ribbon red of the game's popup title, and the green of its buttons. */
	public static inline var RED = 0xE3161E;

	public static inline var GREEN = 0x19D119;

	/** Text yellow of the game's popup titles (used until a native title is read). */
	public static inline var YELLOW = 0xFFE330;

	public static inline var BUTTON_CORNER = 18;

	public static inline var BORDER = 2.5;

	public static var font = "_sans";
	public static var embedded = false;

	/** From 10 000 up, a space every three digits: 50000 -> "50 000" (5000 stays "5000"). */
	public static function thousands(value:Int):String {
		var digits = Std.string(value < 0 ? -value : value);
		if (digits.length < 5)
			return Std.string(value);
		var groups:Array<String> = [];
		while (digits.length > 3) {
			groups.unshift(digits.substr(digits.length - 3));
			digits = digits.substr(0, digits.length - 3);
		}
		groups.unshift(digits);
		return (value < 0 ? "-" : "") + groups.join(" ");
	}

	/** Takes the font of a native text field (a native button caption). */
	public static function useFont(field:TextField):Void {
		if (field == null || field.defaultTextFormat == null || field.defaultTextFormat.font == null)
			return;
		font = field.defaultTextFormat.font;
		embedded = field.embedFonts;
	}

	/** A yellow glow like the one around the game's yellow ribbon titles. */
	public static function yellowGlow(color:Int = YELLOW):GlowFilter {
		return new GlowFilter(color, 1, 7, 7, 2.2, 2);
	}

	public static function outline():GlowFilter {
		return new GlowFilter(0x000000, 1, 2, 2, 8, 1);
	}

	/** A green button in the style of Ascension Helper's buttons, sized to the rectangle. */
	public static function button(facade:DBFacade, parent:DisplayObjectContainer, label:String, rect:Rectangle, callback:Void->Void,
			?captionSize:Float, ?border:Float, palette:Int = 0):UIButton {
		var root = new MovieClip();
		root.x = rect.x;
		root.y = rect.y;
		parent.addChild(root);
		function paint(over:Bool):Void {
			var g = root.graphics;
			g.clear();
			var matrix = new openfl.geom.Matrix();
			matrix.createGradientBox(rect.width, rect.height, Math.PI / 2);
			// The border is drawn inside the rectangle, so the button's outer size is exactly the rectangle.
			// Thin like the game's buttons: a share of the height (the card squares pass the same share).
			var line = border != null ? border : Math.max(1.2, rect.height * 0.045);
			g.lineStyle(line, 0x050800);
			var fill = colors(palette, over);
			g.beginGradientFill(openfl.display.GradientType.LINEAR, fill, [1, 1, 1], [0, 105, 255], matrix);
			var corner = Math.min(BUTTON_CORNER, Math.min(rect.width, rect.height) * 0.3);
			g.drawRoundRect(line / 2, line / 2, rect.width - line, rect.height - line, corner, corner);
			g.endFill();
		}
		paint(false);
		var field = new TextField();
		field.name = "caption";
		field.embedFonts = embedded;
		field.mouseEnabled = false;
		field.selectable = false;
		field.filters = [outline()];
		root.addChild(field);
		var button = new UIButton(facade, root);
		button.label = field;
		button.releaseCallback = callback;
		root.addEventListener(openfl.events.MouseEvent.MOUSE_OVER, function(_) {
			paint(true);
			try
				facade.menuNavigationController.setFocusedUiObject(button)
			catch (error:Dynamic)
				ErrorLog.report("Could not move controller focus to a button", error);
		});
		root.addEventListener(openfl.events.MouseEvent.MOUSE_OUT, function(_) {
			paint(false);
		});
		button.navigationSelectedInteraction = function() paint(true);
		button.navigationSetToUnselectedInteraction = function() paint(false);
		caption(field, label, rect.width, rect.height, captionSize);
		return button;
	}

	public static inline var GREEN_BUTTON = 0;
	public static inline var RED_BUTTON = 1;
	public static inline var GREY_BUTTON = 2;
	public static inline var BLUE_BUTTON = 3;

	/** Button gradients (top, middle, bottom), normal and hovered: green, red, grey and dark blue. */
	static function colors(palette:Int, over:Bool):Array<Int> {
		return switch (palette) {
			case RED_BUTTON: over ? [0xFF5A5C, 0xDC2A2E, 0x8E1216] : [0xF0383A, 0xC81E22, 0x7A0D10];
			case GREY_BUTTON: over ? [0xB0B0B0, 0x747474, 0x575757] : [0x9A9A9A, 0x626262, 0x494949];
			case BLUE_BUTTON: over ? [0x3F83EC, 0x245DBE, 0x123A80] : [0x2E6FD6, 0x1C4FA8, 0x0E2E6B];
			default: over ? [0x29F511, 0x08B300, 0x177500] : [0x00DF00, 0x00A000, 0x136600];
		}
	}

	/** Centers a caption in a button of this size, shrinking it until it fits. */
	public static function caption(field:TextField, value:String, width:Float, height:Float, ?size:Float):Void {
		var format = new TextFormat(font, Std.int(size != null ? size : Math.min(20, height * 0.54)), 0xFFFFFF, true);
		format.align = "left";
		field.autoSize = "none";
		field.wordWrap = false;
		field.multiline = false;
		field.width = width + 40;
		field.height = height + 20;
		field.defaultTextFormat = format;
		field.text = value.toUpperCase();
		field.setTextFormat(format);
		while (field.textWidth > width - 10 && format.size > 8) {
			format.size = format.size - 1;
			field.defaultTextFormat = format;
			field.setTextFormat(format);
		}
		field.width = field.textWidth + 6;
		field.height = field.textHeight + 4;
		field.x = (width - field.width) / 2;
		field.y = (height - field.height) / 2;
	}

	/**
	 * Lays out colored runs of text word by word, wrapping inside the rectangle, each line centered. Every word
	 * is its own text field, so one word can glow while the others do not. Shrinks the text until it fits.
	 */
	public static function richText(parent:DisplayObjectContainer, segments:Array<Segment>, rect:Rectangle, size:Float, wrap:Bool = true):Sprite {
		var box = new Sprite();
		box.mouseEnabled = false;
		box.mouseChildren = false;
		parent.addChild(box);
		var current = size;
		while (true) {
			while (box.numChildren > 0)
				box.removeChildAt(0);
			var height = layout(box, segments, rect, current, wrap);
			if ((height <= rect.height && box.width <= rect.width + 1) || current <= 10)
				break;
			current = current - 1;
		}
		box.x = rect.x;
		box.y = rect.y + Math.max(0, (rect.height - box.height) / 2);
		return box;
	}

	static function layout(box:Sprite, segments:Array<Segment>, rect:Rectangle, size:Float, wrap:Bool):Float {
		var space = size * 0.3;
		var lines:Array<Array<TextField>> = [[]];
		var widths:Array<Float> = [0];
		var pendingSpace = false;
		for (segment in segments) {
			var words = segment.text.split(" ");
			for (w in 0...words.length) {
				var word = words[w];
				var line = lines.length - 1;
				// Every split point was a space, also one at the end of the previous run.
				if (w > 0)
					pendingSpace = true;
				if (word == "")
					continue;
				var gap = pendingSpace && lines[line].length > 0 ? space : 0;
				pendingSpace = false;
				var field = new TextField();
				var format = new TextFormat(font, Std.int(size), segment.color, true);
				field.defaultTextFormat = format;
				field.embedFonts = embedded;
				field.selectable = false;
				field.mouseEnabled = false;
				field.autoSize = "none";
				field.text = word.toUpperCase();
				field.filters = segment.filters;
				var width = field.textWidth;
				field.width = width + size * 0.6 + 8;
				field.height = field.textHeight + size * 0.3 + 6;
				if (wrap && lines[line].length > 0 && widths[line] + gap + width > rect.width) {
					lines.push([]);
					widths.push(0);
					line++;
					gap = 0;
				}
				field.x = widths[line] + gap - 2;
				widths[line] = widths[line] + gap + width;
				lines[line].push(field);
				box.addChild(field);
			}
		}
		var y = 0.0;
		var lineHeight = size * 1.25;
		for (i in 0...lines.length) {
			var offset = (rect.width - widths[i]) / 2;
			for (field in lines[i]) {
				field.x = field.x + offset;
				field.y = y;
			}
			y = y + lineHeight;
		}
		return y;
	}

	/** An editable number that looks like plain white text in the game font (no box, no background). */
	public static function numberField(parent:DisplayObjectContainer, rect:Rectangle, size:Float):TextField {
		var field = new TextField();
		var format = new TextFormat(font, Std.int(size), 0xFFFFFF, true);
		format.align = "left";
		field.defaultTextFormat = format;
		field.embedFonts = embedded;
		field.type = openfl.text.TextFieldType.INPUT;
		field.selectable = true;
		field.background = false;
		field.border = false;
		field.multiline = false;
		field.wordWrap = false;
		field.restrict = "0-9";
		field.maxChars = 5;
		field.filters = [outline()];
		field.width = rect.width;
		field.height = size * 1.35;
		field.y = rect.y + (rect.height - field.height) / 2;
		// Clicking anywhere in the number's space starts editing, however narrow the number is.
		var hit = new Sprite();
		hit.graphics.beginFill(0, 0);
		hit.graphics.drawRect(rect.x, rect.y, rect.width, rect.height);
		hit.graphics.endFill();
		hit.addEventListener(openfl.events.MouseEvent.CLICK, function(_) {
			if (field.stage != null) {
				field.stage.focus = field;
				field.setSelection(0, field.text.length);
			}
		});
		parent.addChild(hit);
		parent.addChild(field);
		center(field, rect);
		return field;
	}

	/** Keeps the number centered in its space for any number of digits (called after each change). */
	public static function center(field:TextField, rect:Rectangle):Void {
		var width = Math.max(field.textWidth + 10, 24);
		field.width = Math.min(width, rect.width);
		field.x = rect.x + (rect.width - field.width) / 2;
	}

	/**
	 * Where a native object is actually painted (alpha at least half), in the given space. The game's
	 * buttons have invisible parts and extras (the key picture), so their bounds are larger than the face.
	 * The objects in hide are hidden while measuring.
	 */
	public static function visibleBounds(node:DisplayObject, space:DisplayObject, hide:Array<DisplayObject>):Rectangle {
		var local = node.getBounds(node);
		if (local.width <= 0 || local.height <= 0)
			return null;
		// 1/0, not Bool: compiled mode can read Bools back from arrays as numbers.
		var shown:Array<Int> = [];
		for (h in hide) {
			shown.push(h.visible ? 1 : 0);
			h.visible = false;
		}
		var result:Rectangle = null;
		try {
			var k = 2.0;
			var bmp = new openfl.display.BitmapData(Math.ceil(local.width * k) + 2, Math.ceil(local.height * k) + 2, true, 0);
			bmp.draw(node, new openfl.geom.Matrix(k, 0, 0, k, -local.x * k, -local.y * k));
			var r = bmp.getColorBoundsRect(0x80000000, 0, false);
			bmp.dispose();
			if (r.width > 0 && r.height > 0) {
				var a = space.globalToLocal(node.localToGlobal(new openfl.geom.Point(local.x + r.x / k, local.y + r.y / k)));
				var b = space.globalToLocal(node.localToGlobal(new openfl.geom.Point(local.x + r.right / k, local.y + r.bottom / k)));
				result = new Rectangle(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y));
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not measure a native button", error);
		}
		for (i in 0...hide.length)
			hide[i].visible = shown[i] == 1;
		return result;
	}
}
