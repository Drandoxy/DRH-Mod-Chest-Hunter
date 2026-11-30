package mods.chest_hunter;

import openfl.display.Sprite;
import openfl.events.Event;
import openfl.geom.Rectangle;

/** A short note in a dark box with a gold rim, shown over a popup for a few seconds. */
class Note {
	/** Shows the note centered on centerX with its bottom at bottomY; replaces the previous one. */
	public static function show(parent:Sprite, centerX:Float, bottomY:Float, width:Float, text:String, filters:Array<openfl.filters.BitmapFilter>,
			seconds:Float, ?previous:Sprite):Sprite {
		if (previous != null && previous.parent != null)
			previous.parent.removeChild(previous);
		var b = new Sprite();
		b.mouseEnabled = false;
		b.mouseChildren = false;
		var words = Look.richText(b, [new Segment(text, 0xFFFFFF, filters)], new Rectangle(18, 12, width - 36, 80), 15);
		var height = words.y + words.height + 14;
		b.graphics.lineStyle(2, 0xFFD000);
		b.graphics.beginFill(0x1A0C02, 0.94);
		b.graphics.drawRoundRect(0, 0, width, height, 18, 18);
		b.graphics.endFill();
		b.x = centerX - width / 2;
		b.y = bottomY - height;
		parent.addChild(b);
		var until = haxe.Timer.stamp() + seconds;
		var tick:Event->Void = null;
		tick = function(_:Event) {
			if (haxe.Timer.stamp() < until && b.parent != null)
				return;
			b.removeEventListener(Event.ENTER_FRAME, tick);
			if (b.parent != null)
				b.parent.removeChild(b);
		};
		b.addEventListener(Event.ENTER_FRAME, tick);
		return b;
	}
}
