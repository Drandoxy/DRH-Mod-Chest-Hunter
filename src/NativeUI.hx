package mods.chest_hunter;

import brain.assetRepository.SwfAsset;
import facade.DBFacade;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;

/** The game's level star with the weapon level, as Ascension Helper draws it on weapon tiles. */
class NativeUI {
	public var asset:SwfAsset;

	var fontName:String;
	var embedded = false;

	public function new(asset:SwfAsset, facade:DBFacade) {
		this.asset = asset;
		var original:TextField = null;
		try {
			var template = clip("avatar_tooltip");
			original = cast child(template, "level_star_label");
		} catch (error:Dynamic) {
			ErrorLog.report("Could not read the game's level font, using a plain font", error);
		}
		fontName = original == null ? "_sans" : original.defaultTextFormat.font;
		embedded = original != null && original.embedFonts;
	}

	public static function child(parent:DisplayObjectContainer, name:String):DisplayObject {
		if (parent == null)
			return null;
		return parent.getChildByName(name);
	}

	public function clip(name:String):MovieClip {
		var value:MovieClip = cast asset.instantiateRuntimeSymbol(name, []);
		if (value == null)
			throw "Missing native UI asset: " + name;
		return value;
	}

	public static function fit(node:DisplayObject, rect:Rectangle):Void {
		node.scaleX = node.scaleY = 1;
		var b = node.getBounds(node);
		if (b.width <= 0 || b.height <= 0)
			return;
		var scale = Math.min(rect.width / b.width, rect.height / b.height);
		node.scaleX = node.scaleY = scale;
		node.x = rect.x + (rect.width - b.width * scale) / 2 - b.x * scale;
		node.y = rect.y + (rect.height - b.height * scale) / 2 - b.y * scale;
	}

	public static function setLevel(group:Sprite, value:String):Void {
		var label:TextField = cast group.getChildByName("level");
		var format = label.defaultTextFormat;
		format.align = "left";
		label.defaultTextFormat = format;
		label.text = value;
		label.setTextFormat(format);
		label.width = label.textWidth + 4;
		label.height = label.textHeight + 4;
		label.x = (48 - label.width) / 2;
		label.y = (48 - label.height) / 2;
	}

	public function star(parent:DisplayObjectContainer):Sprite {
		var template = clip("avatar_tooltip");
		var star = child(template, "star");
		var level:TextField = cast child(template, "level_star_label");
		if (star == null || level == null)
			throw "Native level star is unavailable";
		var group = new Sprite();
		parent.addChild(group);
		group.addChild(star);
		if (Std.isOfType(star, MovieClip)) {
			var animated:MovieClip = cast star;
			animated.stop();
		}
		fit(star, new Rectangle(0, 0, 48, 48));
		var number = new TextField();
		var format = new TextFormat(fontName, 16, 0xFFFFFF, true);
		format.align = "center";
		number.defaultTextFormat = format;
		number.embedFonts = embedded;
		number.autoSize = "none";
		number.width = 48;
		number.height = 24;
		number.y = 12;
		number.name = "level";
		number.text = "1";
		number.mouseEnabled = false;
		number.filters = [new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 6, 1)];
		group.addChild(number);
		setLevel(group, "1");
		group.name = "chestHunterLevel";
		group.mouseChildren = false;
		group.mouseEnabled = false;
		return group;
	}

	public function dispose():Void {}
}
