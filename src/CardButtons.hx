package mods.chest_hunter;

import account.ChestInfo;
import brain.uI.UIButton;
import facade.DBFacade;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.geom.Rectangle;
import uI.inventory.UIInventory;

/**
 * The square + buttons on the inventory chest card, right of UNLOCK (open more) and ABANDON (abandon more),
 * each as tall as the button next to it. They join the game's controller navigation: right from UNLOCK or
 * ABANDON reaches them, and right from them goes where the game's buttons went before.
 */
class CardButtons {
	var facade:DBFacade;
	var hunter:Hunter;
	var inventory:UIInventory;
	var cards:Array<Dynamic> = [];
	var opens:Array<UIButton> = [];
	var abandons:Array<UIButton> = [];
	var plusOpens:Array<UIButton> = [];
	var plusAbandons:Array<UIButton> = [];

	public function new(facade:DBFacade, hunter:Hunter) {
		this.facade = facade;
		this.hunter = hunter;
	}

	public function attached(inv:UIInventory):Bool {
		return inventory != null && inventory == inv;
	}

	public function mount(inv:UIInventory):Void {
		detach();
		inventory = inv;
		// The storage chest card and the item box card are both chest cards with the same buttons.
		var list:Array<Dynamic> = [inv.chestCard, Reflect.field(inv, "mConsumableChestCard")];
		for (card in list) {
			if (card == null)
				continue;
			try
				add(card)
			catch (error:Dynamic)
				ErrorLog.report("Could not add the buttons to a chest card", error);
		}
	}

	function add(card:Dynamic):Void {
		var open:UIButton = cast Reflect.field(card, "mChestCardOpenButton");
		var abandon:UIButton = cast Reflect.field(card, "mChestCardAbandonButton");
		if (open == null || abandon == null || open.root == null || abandon.root == null)
			return;
		var parent = open.root.parent;
		if (parent == null || abandon.root.parent != parent)
			return;
		Look.useFont(abandon.label);
		var openRect = measure(open, parent);
		var abandonRect = measure(abandon, parent);
		var gap = abandonRect.height * 0.2;
		var plusOpen = Look.button(facade, parent, "+", square(openRect, gap), function() clicked(card, true), openRect.height * 0.9, openRect.height * 0.045);
		var plusAbandon = Look.button(facade, parent, "+", square(abandonRect, gap), function() clicked(card, false), abandonRect.height * 0.9, abandonRect.height * 0.045);
		cards.push(card);
		opens.push(open);
		abandons.push(abandon);
		plusOpens.push(plusOpen);
		plusAbandons.push(plusAbandon);
	}

	static function square(rect:Rectangle, gap:Float):Rectangle {
		return new Rectangle(rect.right + gap, rect.y, rect.height, rect.height);
	}

	/** The painted face of a native button (border included), without its caption and key picture. */
	static function measure(button:UIButton, space:DisplayObject):Rectangle {
		var root:DisplayObjectContainer = button.root;
		var hide:Array<DisplayObject> = [];
		var pick = root.getChildByName("pick");
		if (pick != null)
			hide.push(pick);
		if (button.label != null)
			hide.push(button.label);
		var painted = Look.visibleBounds(root, space, hide);
		return painted != null ? painted : face(root, space);
	}

	/**
	 * Fallback: the button's own face, without the key picture UNLOCK carries (it sticks out of the button). Each
	 * child is measured separately, so a hidden or empty key holder does not change the size.
	 */
	static function face(root:DisplayObjectContainer, space:DisplayObject):Rectangle {
		var result:Rectangle = null;
		for (i in 0...root.numChildren) {
			var child = root.getChildAt(i);
			if (child == null || child.name == "pick" || !child.visible)
				continue;
			var b = child.getBounds(space);
			if (b.width <= 0 || b.height <= 0)
				continue;
			result = result == null ? b : result.union(b);
		}
		return result == null ? root.getBounds(space) : result;
	}

	function clicked(card:Dynamic, open:Bool):Void {
		var chest:ChestInfo = cast Reflect.field(card, "mChestInfo");
		if (chest == null || chest.isFromDungeonSummary())
			return;
		var kind = Chests.kind(chest);
		if (open)
			hunter.openMore(kind);
		else
			hunter.abandonMore(kind);
	}

	/** Re-links controller navigation; the game clears the card's links each time it shows another item. */
	public function tick():Void {
		for (i in 0...cards.length) {
			try {
				insert(opens[i], plusOpens[i]);
				insert(abandons[i], plusAbandons[i]);
				if (plusOpens[i].downNavigation != plusAbandons[i]) {
					plusOpens[i].clearDownNavigation();
					plusOpens[i].downNavigation = plusAbandons[i];
				}
				if (plusAbandons[i].upNavigation != plusOpens[i]) {
					plusAbandons[i].clearUpNavigation();
					plusAbandons[i].upNavigation = plusOpens[i];
				}
			} catch (error:Dynamic) {
				ErrorLog.report("Could not link the + buttons for the controller", error);
			}
		}
	}

	static function insert(native:UIButton, plus:UIButton):Void {
		if (native.rightNavigation == plus)
			return;
		var onward = native.rightNavigation;
		native.clearRightNavigation();
		native.rightNavigation = plus;
		plus.clearLeftNavigation();
		plus.leftNavigation = native;
		plus.clearRightNavigation();
		if (onward != null)
			plus.rightNavigation = onward;
	}

	public function detach():Void {
		for (i in 0...cards.length) {
			try {
				// Give the game's buttons their onward links back.
				for (pair in [[opens[i], plusOpens[i]], [abandons[i], plusAbandons[i]]]) {
					if (pair[0].rightNavigation == pair[1]) {
						var onward = pair[1].rightNavigation;
						pair[0].clearRightNavigation();
						if (onward != null)
							pair[0].rightNavigation = onward;
					}
				}
			} catch (error:Dynamic) {
				ErrorLog.report("Could not restore the chest card links", error);
			}
			for (b in [plusOpens[i], plusAbandons[i]]) {
				if (b.root != null && b.root.parent != null)
					b.root.parent.removeChild(b.root);
				b.destroy();
			}
		}
		cards = [];
		opens = [];
		abandons = [];
		plusOpens = [];
		plusAbandons = [];
		inventory = null;
	}
}
