package game

officer_name :: proc(id:int)->string {
    names:=[9]string{"Bram","Linn","Odo","Maud","Vey","Holt","Kitt","Ansel","Reeve"}
    if id<1 || id>9 {return ""}
    return names[id-1]
}
description :: proc(p,k,which:int)->string {
    if p<0 || p>=4 || k<0 || k>=7 {return ""}

    jobs:=[4][7][4]string{
        {
            {"Guard","Shield Leap","Block 4 for an ally within 1 hex.","Guards"},
            {"Knight","Ride By","Block 4 up to 2 dry hexes away. Pikes stop you.","Riders"},
            {"Sentinel","Shield Wall","Block 4 twice within 1 hex, on one flank only.","Shieldmen"},
            {"Griffin Rider","Lift","Fly 3 hexes to block 4 for one ally.","Hawks"},
            {"Lancer","Charge","Ride 3 steps straight: shove and add 4 damage.","Outriders"},
            {"Paladin","Holy Block","Block 4 and heal the ally for 2 HP. Reach 1.","Squires"},
            {"Siege Guard","Shield Roof","Block 4 twice within 2 hexes. Lose 1 step.","Ram crew"},

        },{
            {"Archer","Fire Arrow","Shoot 3 hexes. A hit burns reed cover.","Archers"},
            {"Scout","Parting Shot","Shoot 3 hexes, then pull back next turn if able.","Runners"},
            {"Sniper","Long Shot","Still: 5 damage at 4 hexes. Moving: reach 3.","Spotters"},
            {"Falconer","Flush","Ignore cover and shove on a hit. Reach 3.","Hawks"},
            {"Horse Archer","Side Shot","Shoot past shields. Horses cannot ford shoals.","Outriders"},
            {"Siege Archer","Piercing Shot","Fire a second arrow for 2 damage. Reach 3.","Bow crew"},
            {"Wind Archer","Gale Shot","Shoot 4 hexes past ridges and cover. No fire.","Spirits"},
        },{

            {"Mage","Fireball","Deal 4 damage at 3 hexes. Burn reeds.","Apprentices"},
            {"Fire Mage","Fire Wall","Burn for 2 damage in each of 2 more waves if in reach.","Torchbearers"},
            {"Frost Mage","Ice Bridge","Freeze shoals as you cross. Slow foes 1 step. No fire.","Spirits"},
            {"Dragon Rider","Fire Sweep","Fly over water. Scorch up to 2 extra troops.","Drakes"},
            {"Sun Priest","Sunbeam","Strip armor for 2 more waves. Reach 3 hexes.","Acolytes"},
            {"Ice Knight","Rush","Move for 3 extra damage. Reach falls to 2.","Skaters"},
            {"Storm Caller","Hail","Hit a second adjacent foe for 3 damage.","Ravens"},
        },{
            {"Cleric","Mend","Heal 3 HP within 2 hexes or guard an ally.","Monks"},

            {"Priestess","Blessing","Heal 3 HP and add 2 guard for this wave.","Sisters"},
            {"Bard","Quick Step","Heal 3 HP. Give 1 step next turn, not guard.","Pipers"},
            {"Abbess","Sanctuary","Heal 4 HP and add 4 guard for this wave.","Nuns"},
            {"Angel","Mercy","Save an ally at 1 HP within 3 hexes. Once per clash.","Pages"},
            {"War Drummer","Rally","Heal 4 HP and stop the ally retreating.","Drummers"},
            {"Swan Rider","Echo","Ford shoals. Heal up to 2 allies for 4 HP each.","Water birds"},
        },
    }
    if which==4 {return officer_name(p+1)}

    if which<0 || which>3 {return ""}
    return jobs[p][k][which]
}
gear :: proc(p,k:int)->int {
    if p<0 || p>=4 || k<0 || k>3 {return 0}
    if k==0 {return g.equipped[p]}
    return int(g.owned[p][k-1])
}
item_text :: proc(p,k,which:int)->string {

    if p<0 || p>=4 || k<1 || k>3 || which<0 || which>1 {return ""}
    items:=[12][2]string{
        {"Gull Pin","Bram takes hits for allies 1 hex farther away."},
        {"Lead Boots","Stop Bram's first shove each clash, not damage."},
        {"Arm Brace","Bram blocks 2 more for allies, not himself."},
        {"Spyglass","Linn shoots 1 hex farther when standing still."},
        {"Oil Flask","Linn adds 2 damage against foes in reeds."},
        {"Twin Quiver","Linn fires 1 extra arrow on her first volley."},
        {"Coal Ring","Odo adds 2 damage against Holt's company."},

        {"Silk Fan","Odo hits 1 extra troop for 2 fire damage."},
        {"Reed Skis","Odo crosses reeds for 1 step instead of 2."},
        {"Hymnal","Maud heals 1 more wounded ally in range."},
        {"Pearl Crown","Maud heals 2 extra HP, up to full health."},
        {"Censer","Save 1 of Maud's troops at 1 HP per clash."},
    }
    return items[3*p+k-1][which]
}
// Body IDs never depend on the number of survivors.

captain :: proc(id:int)->int {
    if id<10 {return id}
    return 1+(id-10)/4
}
soldier :: proc(id,slot:int)->int {return 10+(id-1)*4+slot}
faction :: proc(id:int)->int {return captain(id)<=4 ? 1 : -1}
specialty :: proc(id:int)->int {
    p:=captain(id)
    return p<=4 ? p-1 : (p-5)%4

}
class_of :: proc(id:int)->int {
    p:=captain(id)-1
    if p<0 || p>=4 {return 0}
    h:=g.s.hero[p]
    if h.star==0 {return h.line}
    return 2+(h.line-1)*2+h.star
}
accessory :: proc(id:int)->int {return gear(captain(id)-1,0)}

full_hp :: proc(id:int)->int {
    maxima:=[9]int{12,6,8,9,8,14,12,10,10}
    if id<1 || id>9 {return 0}
    return maxima[id-1]+int(class_of(id)>0)+int(class_of(id)>2)
}
weapon :: proc(id:int)->string {
    names:=[8]string{"Gull shield","Yew bow","Sun staff","Brass bell","Hawk bow","Forked pike","Hook axe","Hand chime"}
    return names[clamp(id-1,0,7)]
}

enemy_skill :: proc(id:int)->string {
    names:=[4]string{"Heart Shot","Pike Drive","Hook Cut","Toll of Life"}
    return names[specialty(id)]
}
skill_name :: proc(id:int)->string {
    if id<1 {return ""}
    if id>=10 {return "Company volley"}
    if id>4 {return enemy_skill(id)}
    return description(id-1,class_of(id),1)
}
