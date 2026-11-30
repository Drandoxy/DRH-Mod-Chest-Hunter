package mods.chest_hunter;

import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;
import openfl.geom.Rectangle;

/**
 * A list area that scrolls when its content is taller than the view: mouse wheel anywhere over it, or
 * Ascension Helper's scroll bar (slim dark track, gold arrows, gold handle) on the right.
 */
class Scroller {
	public static inline var BAR = 30.;

	/** Put the list's rows in here; positions are relative to the view's top left. */
	public var content(default, null):Sprite;

	var view:Rectangle;
	var viewport:Sprite;
	var track:Sprite;
	var thumb:Sprite;
	var arrows:Array<Sprite> = [];
	var contentHeight = 0.;
	var offset = 0.;
	var step = 40.;
	var dragging = false;
	var grabOffset = 0.;
	var dragStage:openfl.display.Stage;

	public function new(parent:Sprite, view:Rectangle, step:Float) {
		this.view = view;
		this.step = step;
		viewport = new Sprite();
		viewport.x = view.x;
		viewport.y = view.y;
		viewport.graphics.beginFill(0, 0.01);
		viewport.graphics.drawRect(0, 0, view.width, view.height);
		viewport.graphics.endFill();
		viewport.scrollRect = new Rectangle(0, 0, view.width, view.height);
		parent.addChild(viewport);
		content = new Sprite();
		viewport.addChild(content);
		viewport.addEventListener(MouseEvent.MOUSE_WHEEL, wheel);
	}

	/** Call once the rows are in: adds the scroll bar when they do not fit. */
	public function done(parent:Sprite, height:Float):Void {
		contentHeight = height;
		if (contentHeight <= view.height + 1)
			return;
		var length = view.height - 24;
		track = new Sprite();
		parent.addChild(track);
		track.x = view.right - BAR / 2 - 2.5;
		track.y = view.y + 12;
		track.graphics.lineStyle(1, 0x130A02);
		track.graphics.beginFill(0x241003, 1);
		track.graphics.drawRoundRect(0, 0, 5, length, 3, 3);
		track.graphics.endFill();
		for (bottom in [false, true]) {
			var arrow = new Sprite();
			parent.addChild(arrow);
			arrow.x = track.x + 2.5;
			arrow.y = bottom ? track.y + length + 3 : track.y - 9;
			arrow.graphics.lineStyle(1.5, 0x130A02);
			arrow.graphics.beginFill(0xFFC600);
			arrow.graphics.moveTo(-5, bottom ? 0 : 6);
			arrow.graphics.lineTo(5, bottom ? 0 : 6);
			arrow.graphics.lineTo(0, bottom ? 6 : 0);
			arrow.graphics.lineTo(-5, bottom ? 0 : 6);
			arrow.graphics.endFill();
			arrow.mouseEnabled = false;
			arrows.push(arrow);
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

	public function scrolling():Bool {
		return track != null;
	}

	function wheel(e:MouseEvent):Void {
		e.stopImmediatePropagation();
		scroll(offset - e.delta * step);
	}

	function maximum():Float {
		return Math.max(0, contentHeight - view.height);
	}

	function scroll(value:Float):Void {
		offset = Math.max(0, Math.min(value, maximum()));
		content.y = -offset;
		drawThumb();
	}

	function drawThumb():Void {
		if (thumb == null)
			return;
		var length = view.height - 24;
		var thumbHeight = 26.;
		thumb.graphics.clear();
		thumb.graphics.lineStyle(1.5, 0x130A02);
		thumb.graphics.beginFill(0xFFD000, 1);
		thumb.graphics.drawRoundRect(-3.5, 0, 12, thumbHeight, 12, 12);
		thumb.graphics.endFill();
		var max = maximum();
		thumb.y = max <= 0 ? 0 : offset / max * (length - thumbHeight);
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

	public function dispose():Void {
		end(null);
	}
}
