package mods.chest_hunter;

import brain.stateMachine.State;
import brain.stateMachine.StateMachine;
import facade.DBFacade;
import mods.api.Context;
import openfl.events.Event;
import town.InventoryTownSubState;
import uI.inventory.UIInventory;

/**
 * Chest Hunter: square + buttons on the inventory chest card. The one next to ABANDON abandons many chests of
 * the selected type at once; the one next to UNLOCK (open more) is coming later. Everything chest-related is
 * logged to chest-hunter-log.txt in the mod's data folder.
 */
class Main extends mods.api.Mod {
	var ctx:Context;
	var log:ChestLog;
	var hunter:Hunter;
	var memoryRelease:MemoryRelease;
	var cards:CardButtons;
	var inventoryState:State;
	var subs:Array<modding.ModSubscription> = [];
	var next = 0.0;
	var nextSnapshot = 0.0;
	var alive = false;

	override public function init(context:Context):Void {
		ctx = context;
		ErrorLog.reset(function(message) context.log(message));
		subs.push(ctx.core.onStateEnter(function(machine:StateMachine, state:State) {
			if (Std.isOfType(state, InventoryTownSubState))
				inventoryState = state;
		}));
		subs.push(ctx.core.onStateExit(function(machine:StateMachine, state:State) {
			if (state == inventoryState) {
				inventoryState = null;
				if (cards != null)
					cards.detach();
			}
		}));
	}

	override public function ready(context:Context):Void {
		alive = true;
		log = new ChestLog(ctx.data, function(message) ctx.log(message));
		hunter = new Hunter(facade, log, refreshInventory, function():Dynamic return currentInventory());
		hunter.keepSettings = new KeepSettings(ctx.data);
		hunter.fullInventoryActive = function():Bool return ctx.isActive("full_inventory");
		memoryRelease = new MemoryRelease(ctx);
		ctx.overlay.addEventListener(Event.ENTER_FRAME, frame);
	}

	function facade():DBFacade {
		return ctx == null || ctx.core == null ? null : ctx.core.facade;
	}

	function currentInventory():UIInventory {
		if (inventoryState == null)
			return null;
		var inv:UIInventory = cast Reflect.field(inventoryState, "mUIInventory");
		if (inv == null || inv.root == null || inv.root.stage == null)
			return null;
		return inv;
	}

	/** After abandoning: the game's own refresh, as after one abandoned chest. */
	function refreshInventory():Void {
		var inv = currentInventory();
		if (inv != null)
			inv.refresh(true);
	}

	function frame(_:Event):Void {
		if (!alive)
			return;
		var now = haxe.Timer.stamp();
		try
			hunter.frame(now)
		catch (error:Dynamic)
			ErrorLog.report("Abandon run step failed", error);
		// With Game Booster on, it gives the memory back (same code); otherwise Chest Hunter does.
		if (!ctx.isActive("game_booster"))
			memoryRelease.tick(now);
		if (now < next)
			return;
		next = now + 0.25;
		try {
			var f = facade();
			if (f == null)
				return;
			log.watch(f);
			var inv = currentInventory();
			if (inv == null) {
				if (cards != null)
					cards.detach();
			} else {
				if (cards == null)
					cards = new CardButtons(f, hunter);
				if (!cards.attached(inv))
					cards.mount(inv);
				cards.tick();
			}
			// Chest counts, keys and storage are logged when they change, so the game's own UNLOCK and
			// ABANDON show up in the log too.
			if (now >= nextSnapshot) {
				nextSnapshot = now + 1;
				log.snapshot(f, hunter.busy ? "during a run" : "inventory changed");
			}
		} catch (error:Dynamic) {
			ErrorLog.report("Chest Hunter tick failed", error);
		}
	}

	override public function dispose():Void {
		alive = false;
		if (ctx != null)
			ctx.overlay.removeEventListener(Event.ENTER_FRAME, frame);
		for (s in subs)
			s.cancel();
		subs = [];
		if (cards != null)
			cards.detach();
		if (hunter != null)
			hunter.dispose();
		if (log != null)
			log.unwatch();
		ErrorLog.reset();
	}
}
