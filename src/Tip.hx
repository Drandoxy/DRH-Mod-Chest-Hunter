package mods.chest_hunter;

import openfl.display.DisplayObject;
import openfl.display.Sprite;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;

/**
 * The hover pop-up for item box results: name, description and equip limit, in the inventory's colors on a
 * wooden box that is 75% solid (25% see-through).
 */
class Tip {
	public var root(default, null):Sprite;

	var area:Rectangle;

	public function new(parent:Sprite, area:Rectangle) {
		this.area = area;
		root = new Sprite();
		root.mouseEnabled = false;
		root.mouseChildren = false;
		root.visible = false;
		parent.addChild(root);
	}

	/** Shows the pop-up above the target (below it when there is no room above), inside the popup area. */
	public function show(target:DisplayObject, name:String, description:String, extra:String):Void {
		var parent = root.parent;
		if (parent == null || target == null)
			return;
		while (root.numChildren > 0)
			root.removeChildAt(0);
		root.graphics.clear();
		var width = Math.min(390., area.width * 0.9);
		var pad = 12.;
		var y = pad;
		var title = field(name.toUpperCase(), 15, 0xFFD21F, width - pad * 2);
		title.x = pad;
		title.y = y;
		root.addChild(title);
		y = y + title.height + 4;
		if (description != "") {
			var body = field(description, 16, 0xFFFFFF, width - pad * 2);
			body.x = pad;
			body.y = y;
			root.addChild(body);
			y = y + body.height + 4;
		}
		if (extra != "") {
			var more = field(extra, 17, 0xFFD21F, width - pad * 2);
			more.x = pad;
			more.y = y;
			root.addChild(more);
			y = y + more.height + 2;
		}
		var height = y + pad - 2;
		var g = root.graphics;
		g.lineStyle(3, 0x2A1505, 0.9);
		g.beginFill(0x6B3B16, 0.94);
		g.drawRoundRect(0, 0, width, height, 14, 14);
		g.endFill();
		g.lineStyle(1.5, 0xB9793A, 0.6);
		g.drawRoundRect(4, 4, width - 8, height - 8, 10, 10);
		var b = target.getBounds(parent);
		var x = b.x + (b.width - width) / 2;
		// Under the item; above it when the bottom would leave the screen; under again if above does not fit either.
		var top = b.bottom + 6;
		if (!fits(parent, top, height) && fits(parent, b.y - height - 6, height))
			top = b.y - height - 6;
		root.x = Math.max(area.x - 20, Math.min(x, area.right + 20 - width));
		root.y = top;
		root.visible = true;
		parent.setChildIndex(root, parent.numChildren - 1);
	}

	/** Whether a box from y to y + height (in parent space) is fully on the screen. */
	static function fits(parent:openfl.display.DisplayObjectContainer, y:Float, height:Float):Bool {
		if (parent.stage == null)
			return true;
		var a = parent.localToGlobal(new openfl.geom.Point(0, y));
		var b = parent.localToGlobal(new openfl.geom.Point(0, y + height));
		return Math.min(a.y, b.y) >= 0 && Math.max(a.y, b.y) <= parent.stage.stageHeight;
	}

	public function hide():Void {
		root.visible = false;
	}

	public function dispose():Void {
		if (root.parent != null)
			root.parent.removeChild(root);
	}

	static function field(text:String, size:Int, color:Int, width:Float):TextField {
		var f = new TextField();
		var format = new TextFormat(Look.font, size, color, true);
		format.align = "center";
		f.defaultTextFormat = format;
		f.embedFonts = Look.embedded;
		f.multiline = true;
		f.wordWrap = true;
		f.selectable = false;
		f.mouseEnabled = false;
		f.width = width;
		f.text = text;
		f.height = f.textHeight + 8;
		f.filters = [new openfl.filters.GlowFilter(0x1A0D04, 1, 2, 2, 6, 1)];
		return f;
	}
}
