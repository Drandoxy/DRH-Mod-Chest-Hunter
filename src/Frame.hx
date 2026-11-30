package mods.chest_hunter;

import openfl.display.BitmapData;
import openfl.display.DisplayObject;
import openfl.display.MovieClip;
import openfl.geom.Rectangle;

/**
 * A picture of an inventory grid slot's wooden frame. Only the slot's own art (its first child) is drawn: the
 * item shown in the slot and anything other mods add to it (level stars, overlays) are left out, so the frame
 * has the same size on every inventory tab.
 */
class Frame {
	/** The picture is drawn this many times larger than the slot, so it stays sharp when shown bigger. */
	public static inline var SCALE = 3.0;

	/** The frame art's bounds in the slot's space. */
	public static function bounds(slot:MovieClip):Rectangle {
		if (slot.numChildren == 0)
			return slot.getBounds(slot);
		return slot.getChildAt(0).getBounds(slot);
	}

	/** Drawn at SCALE from bounds(slot); null when it cannot be drawn. */
	public static function copy(slot:MovieClip):BitmapData {
		var hide:Array<DisplayObject> = [];
		// 1/0, not Bool: compiled mode can read Bools back from arrays as numbers.
		var shown:Array<Int> = [];
		for (i in 1...slot.numChildren) {
			var child = slot.getChildAt(i);
			hide.push(child);
			shown.push(child.visible ? 1 : 0);
			child.visible = false;
		}
		var result:BitmapData = null;
		try {
			var b = bounds(slot);
			if (b.width > 0 && b.height > 0) {
				result = new BitmapData(Math.ceil(b.width * SCALE) + 2, Math.ceil(b.height * SCALE) + 2, true, 0);
				result.draw(slot, new openfl.geom.Matrix(SCALE, 0, 0, SCALE, -b.x * SCALE, -b.y * SCALE));
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Could not copy the inventory slot frame", error);
			result = null;
		}
		for (i in 0...hide.length)
			hide[i].visible = shown[i] == 1;
		return result;
	}

	/** The painted part of a copy, in the slot's space (bounds(slot) when nothing is painted). */
	public static function painted(slot:MovieClip, picture:BitmapData):Rectangle {
		var b = bounds(slot);
		if (picture == null)
			return b;
		var r = picture.getColorBoundsRect(0xFF000000, 0, false);
		if (r.width <= 0 || r.height <= 0)
			return b;
		return new Rectangle(b.x + r.x / SCALE, b.y + r.y / SCALE, r.width / SCALE, r.height / SCALE);
	}
}
