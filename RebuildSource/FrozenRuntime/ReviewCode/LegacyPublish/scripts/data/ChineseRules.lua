-- Original Chinese economy design for this remake; not extracted KaM values.
return {
 version=1,
 -- Finite, long-lived seams; brine recharges one actual unit per interval.
 minerals={quantities={stone=1200,coal=2000,iron=2000,gold=2000,brine=200},brineRegenTicks=20},
 -- Shared local stand budget; planting keeps the original work animation and growth age.
 forest={maxTrees=20,spacing=2,clearance=1,replantCooldown=300},
 -- Regional reserve: base stock per ware, plus the amount per resident.
 warehouseReserve={
  wtTimber={80,.8},wtStone={80,.8},wtTrunk={40,.5},wtRawStone={40,.5},
  wtCorn={48,.45},wtFlour={48,.45},wtBread={40,.6},wtCuredMeat={20,.3},
  wtSaltFish={20,.3},wtWine={20,.2},wtGrapes={28,.3},wtFish={28,.3},
  wtSausage={24,.3},wtRawMeat={28,.3},wtPig={24,.25},
  wtCoal={60,.6},wtIronOre={40,.5},wtGoldOre={40,.5},wtIron={40,.5},wtGold={28,.25},
  wtLeather={32,.35},wtSkin={28,.3},wtSalt={36,.45},wtBrine={32,.35},wtCopper={100,.65},
  wtWoodenShield={16,0},wtIronShield={16,0},wtLeatherArmor={16,0},wtIronArmor={16,0},
  wtAxe={16,0},wtSword={16,0},wtLance={16,0},wtPike={16,0},wtBow={16,0},wtCrossbow={16,0},wtHorse={16,0},
 },
 schoolFee={ware='wtCopper',amount=10},retrainFee={ware='wtCopper',amount=5},townHallCoinMultiplier=10,
 foodWares={'wtBread','wtCuredMeat','wtWine','wtSaltFish'},
 foodRestore={wtBread=.4,wtCuredMeat=.5,wtWine=.25,wtSaltFish=.4},
}
