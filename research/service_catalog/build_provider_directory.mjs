import fs from "node:fs/promises";
import path from "node:path";
import { FileBlob, SpreadsheetFile } from "@oai/artifact-tool";

const root = process.cwd();
const researchDir = path.join(root, "research/service_catalog");
const workbookPath = path.join(root, "outputs/service_catalog_research/Subscription_Service_Catalog_Research.xlsx");
const reviewDir = path.join(root, "outputs/service_catalog_research");

const countries = {
  IN: "India", US: "United States", GB: "United Kingdom", IE: "Ireland",
  DE: "Germany", FR: "France", ES: "Spain", IT: "Italy", NL: "Netherlands",
  SE: "Sweden", NO: "Norway", DK: "Denmark", FI: "Finland", CA: "Canada",
  AU: "Australia", NZ: "New Zealand", SG: "Singapore", JP: "Japan",
  KR: "South Korea", AE: "United Arab Emirates",
};

const categoryNames = {
  mobile_postpaid: "Mobile postpaid plan", mobile_prepaid_auto: "Mobile prepaid auto-recharge",
  broadband: "Home broadband and fibre", landline_voip: "Landline and VoIP",
  live_tv_cable_dth: "Live TV, cable and DTH", electricity: "Electricity",
  gas_lpg: "Gas, LPG and heating fuel", water_sewer: "Water and sewer",
  waste_recycling: "Waste and recycling service", district_heating: "District heating and shared energy",
  health_insurance: "Health insurance", life_disability_insurance: "Life and disability insurance",
  vehicle_insurance: "Vehicle insurance", home_renter_insurance: "Home, renter and contents insurance",
  other_insurance: "Pet, travel and device insurance", public_transport_pass: "Public transport and season pass",
  tolls_fastag: "Road tolls and auto-recharge", parking: "Parking permit and season parking",
  ev_charging: "EV charging membership", roadside_assistance: "Roadside assistance and motoring club",
  home_security: "Home security and monitoring", storage_rental: "Self-storage and appliance rental",
  meal_grocery_subscription: "Meal kit, grocery and household delivery",
  retail_warehouse_membership: "Retail, warehouse and shopping membership",
  fitness_membership: "Gym, studio and fitness membership",
  public_broadcast_licence: "Public broadcasting licence or fee",
};

const categoryDefaults = {
  mobile_postpaid: ["recurring_bill", "month"], mobile_prepaid_auto: ["recurring_bill", "month"],
  broadband: ["recurring_bill", "month"], landline_voip: ["recurring_bill", "month"],
  live_tv_cable_dth: ["recurring_bill", "month"], electricity: ["recurring_bill", "month|quarter"],
  gas_lpg: ["recurring_bill", "month|quarter"], water_sewer: ["recurring_bill", "month|quarter"],
  waste_recycling: ["recurring_bill", "month|quarter|year"], district_heating: ["recurring_bill", "month|quarter"],
  health_insurance: ["contractual_payment", "month|year"], life_disability_insurance: ["contractual_payment", "month|year"],
  vehicle_insurance: ["contractual_payment", "month|year"], home_renter_insurance: ["contractual_payment", "month|year"],
  other_insurance: ["contractual_payment", "month|year"], public_transport_pass: ["periodic_renewal", "month|year"],
  tolls_fastag: ["recurring_bill", "usage|threshold"], parking: ["periodic_renewal", "month|year"],
  ev_charging: ["cancellable_subscription", "month|year"], roadside_assistance: ["membership", "month|year"],
  home_security: ["cancellable_or_contract", "month|year"], storage_rental: ["contractual_payment", "month"],
  meal_grocery_subscription: ["cancellable_subscription", "week|month"],
  retail_warehouse_membership: ["membership", "year"], fitness_membership: ["membership", "month|year"],
  public_broadcast_licence: ["government_obligation", "month|quarter|year"],
};

const sources = {
  IN: {
    telecom: "https://trai.gov.in/service-providers",
    bills: "https://www.federal.bank.in/bbps-billers",
    categories: "https://www.phonepe.com/terms-conditions/recharge-bills/",
  },
  US: { telecom: "https://help.bdc.fcc.gov/hc/en-us/articles/13532984820379-What-s-on-the-National-Broadband-Map" },
  GB: { telecom: "https://www.ofcom.org.uk/mobile", energy: "https://www.ofgem.gov.uk/energy-regulation/domestic-and-non-domestic/metering/smart-meters/smart-meter-performance" },
  IE: { telecom: "https://www.comreg.ie/industry/electronic-communications/market-information/quarterly-key-data-report/quarterly-key-data-report-q3-2025/", energy: "https://www.cru.ie/en-ie/consumer-information/switch-supplier/energy-suppliers-in-ireland/" },
  DE: { energy: "https://bundesnetzagentur.de/DE/Vportal/Energie/KuendigungLieferantenwechsel/Lieferantenwechsel/start.html" },
  FR: { energy: "https://www.energie-info.fr/l-electricite-et-le-gaz-en-france/" },
  ES: { telecom: "https://www.cnmc.es/sectores-que-regulamos/telecomunicaciones/calidad-servicios", energy: "https://sede.cnmc.gob.es/listado/censo/2" },
  IT: { telecom: "https://www.agcom.it/comunicazione/comunicati-stampa/osservatorio-sulle-comunicazioni-n1-2026" },
  NL: { telecom: "https://consument.acm.nl/telefoon-internet-en-televisie/internet-keuze-netneutraliteit-en-snelheid/kan-ik-iedere-telecomaanbieder-kiezen-die-ik-wil" },
  SE: { telecom: "https://pts.se/dokument/tillsyner/pristillsyn-av-termineringstaxor-i-mobila-och-fasta-nat/", energy: "https://www.energimarknadsbyran.se/el/dina-avtal-och-kostnader/valja-elavtal/certifierade-elbolag/" },
  NO: { telecom: "https://nkom.no/ekom-markedet/utfordrerhjelpen/ny-pa-mobil" },
  DK: { energy: "https://ens.dk/analyser-og-statistik/noegletal-om-energiforbrug-og-forsyning" },
  FI: { telecom: "https://www.traficom.fi/en/radio-licences-and-frequencies/use-radio-frequencies/frequencies-and-license-holders-public-mobile-networks" },
  CA: { telecom: "https://crtc.gc.ca/pubs/cmr_ctmr_2025-en.pdf" },
  AU: { telecom: "https://www.accc.gov.au/by-industry/telecommunications-and-internet/mobile-services-regulation/mobile-infrastructure-report/mobile-infrastructure-report-2026", energy: "https://www.aer.gov.au/consumers/understanding-energy/energy-services" },
  NZ: { telecom: "https://www.digital.govt.nz/products-and-services/products-and-services-a-z/taas/taas-supplier-directory", utilities: "https://www.tdr.org.nz/our-role/tdr-members", energy: "https://www.procurement.govt.nz/contracts/electricity/suppliers/" },
  SG: { energy: "https://www.ema.gov.sg/our-energy-story/energy-market-landscape/electricity" },
  JP: { telecom: "https://www.osaka-u.ac.jp/en/international/inbound/support/support-office/procedure/lifeline", energy: "https://www.docomo.ne.jp/denki/" },
  KR: { telecom: "https://www.ktoa.or.kr/en/membercompany-informations/introduce/list", gas: "https://www.kogas.or.kr/site/eng/1060102010000" },
  AE: { telecom: "https://tdra.gov.ae/en/FAQs", utilities: "https://u.ae/en/information-and-services/housing/public-utilities", payments: "https://centralbank.ae/en/our-operations/payments-and-settlements/uae-direct-debit-system-uaedds/" },
};

const providers = [];
function add(countryCode, name, officialUrl, categories, options = {}) {
  const categoryList = Array.isArray(categories) ? categories : [categories];
  for (const categoryId of categoryList) {
    const [serviceModel, commonCadence] = categoryDefaults[categoryId] || ["recurring_service", "month|year"];
    const slug = name.toLowerCase().replace(/&/g, " and ").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
    const sourceKey = options.sourceKey || (categoryId.includes("mobile") || ["broadband", "landline_voip", "live_tv_cable_dth"].includes(categoryId) ? "telecom" : ["electricity", "gas_lpg", "district_heating"].includes(categoryId) ? "energy" : ["water_sewer", "waste_recycling"].includes(categoryId) ? "utilities" : "categories");
    const evidenceUrl = options.evidenceUrl || sources[countryCode]?.[sourceKey] || officialUrl;
    providers.push({
      candidate_id: `${countryCode.toLowerCase()}-${slug}-${categoryId.replace(/_/g, "-")}`,
      country: countries[countryCode], country_code: countryCode, display_name: name,
      category_id: categoryId, category: categoryNames[categoryId] || categoryId,
      provider_kind: options.kind || "private", coverage_scope: options.coverage || "national_or_major_region",
      service_model: serviceModel, common_cadence: options.cadence || commonCadence,
      official_url: officialUrl, evidence_url: evidenceUrl,
      availability_status: options.verified ? "active_verified" : "active_needs_final_qa",
      confidence: options.verified ? "high" : (options.confidence || "medium"),
      verified_date: "2026-10-25", catalog_strategy: "named_provider",
      logo_status: "logo_pending_collection", logo_rights_status: "trademark_review_required",
      notes: options.notes || "Confirm current consumer plan availability, billing entity, and localized statement descriptor before production bundling.",
    });
  }
}

// India: national telecoms plus representative BBPS billers and high-frequency insurance/transport brands.
add("IN", "Airtel", "https://www.airtel.in/", ["mobile_postpaid", "mobile_prepaid_auto", "broadband", "live_tv_cable_dth"], { verified: true });
add("IN", "Reliance Jio", "https://www.jio.com/", ["mobile_postpaid", "mobile_prepaid_auto", "broadband"], { verified: true });
add("IN", "Vi", "https://www.myvi.in/", ["mobile_postpaid", "mobile_prepaid_auto"], { verified: true });
add("IN", "BSNL", "https://www.bsnl.co.in/", ["mobile_postpaid", "mobile_prepaid_auto", "broadband"], { verified: true });
for (const [n,u] of [["ACT Fibernet","https://www.actcorp.in/"],["Asianet Broadband","https://asianetbroadband.in/"],["Hathway","https://www.hathway.com/"]]) add("IN",n,u,"broadband",{verified:true,sourceKey:"bills"});
for (const [n,u] of [["Tata Play","https://www.tataplay.com/"],["Dish TV","https://www.dishtv.in/"],["Sun Direct","https://www.sundirect.in/"],["d2h","https://www.d2h.com/"]]) add("IN",n,u,"live_tv_cable_dth",{verified:true,sourceKey:"bills"});
for (const [n,u] of [["BESCOM","https://bescom.karnataka.gov.in/"],["BSES Rajdhani","https://www.bsesdelhi.com/"],["BSES Yamuna","https://www.bsesdelhi.com/"],["CESC","https://www.cesc.co.in/"],["MSEDCL","https://www.mahadiscom.in/"],["Adani Electricity Mumbai","https://www.adanielectricity.com/"],["Tata Power","https://www.tatapower.com/"],["TANGEDCO","https://www.tangedco.org/"],["UPPCL","https://www.uppcl.org/"]]) add("IN",n,u,"electricity",{verified:true,sourceKey:"bills",kind:"public_or_private",coverage:"state_or_city"});
for (const [n,u] of [["Indraprastha Gas","https://www.iglonline.net/"],["Mahanagar Gas","https://www.mahanagargas.com/"],["Gujarat Gas","https://www.gujaratgas.com/"],["Adani Total Gas","https://www.adanigas.com/"],["GAIL Gas","https://gailgas.com/"]]) add("IN",n,u,"gas_lpg",{verified:true,sourceKey:"bills",kind:"public_or_private",coverage:"state_or_city"});
add("IN","Delhi Jal Board","https://djb.gov.in/","water_sewer",{kind:"public",coverage:"city"});
add("IN","BWSSB","https://bwssb.karnataka.gov.in/","water_sewer",{kind:"public",coverage:"city"});
for (const [n,u,c] of [["LIC","https://licindia.in/","life_disability_insurance"],["SBI Life","https://www.sbilife.co.in/","life_disability_insurance"],["HDFC Life","https://www.hdfclife.com/","life_disability_insurance"],["ICICI Prudential Life","https://www.iciciprulife.com/","life_disability_insurance"],["Star Health","https://www.starhealth.in/","health_insurance"]]) add("IN",n,u,c);
add("IN","NHAI FASTag / IHMCL","https://ihmcl.co.in/","tolls_fastag",{verified:true,sourceKey:"bills",kind:"public"});
add("IN","Delhi Metro","https://www.delhimetrorail.com/","public_transport_pass",{kind:"public",coverage:"city"});

// United States.
for (const [n,u,c] of [["Verizon","https://www.verizon.com/",["mobile_postpaid","broadband"]],["AT&T","https://www.att.com/",["mobile_postpaid","broadband"]],["T-Mobile","https://www.t-mobile.com/",["mobile_postpaid","broadband"]],["Xfinity","https://www.xfinity.com/",["broadband","live_tv_cable_dth"]],["Spectrum","https://www.spectrum.com/",["broadband","live_tv_cable_dth"]],["Cox","https://www.cox.com/",["broadband","live_tv_cable_dth"]]]) add("US",n,u,c,{sourceKey:"telecom"});
for (const [n,u,c] of [["PG&E","https://www.pge.com/",["electricity","gas_lpg"]],["Con Edison","https://www.coned.com/",["electricity","gas_lpg"]],["Duke Energy","https://www.duke-energy.com/","electricity"]]) add("US",n,u,c,{kind:"public_or_private",coverage:"state_or_region"});
for (const [n,u,c] of [["State Farm","https://www.statefarm.com/",["vehicle_insurance","home_renter_insurance","life_disability_insurance"]],["GEICO","https://www.geico.com/","vehicle_insurance"],["Progressive","https://www.progressive.com/",["vehicle_insurance","home_renter_insurance"]]]) add("US",n,u,c);
add("US","AAA","https://www.aaa.com/","roadside_assistance",{coverage:"federation_of_regional_clubs"});
add("US","E-ZPass","https://www.e-zpassiag.com/","tolls_fastag",{kind:"public_or_private",coverage:"multi_state"});
add("US","MTA New York","https://new.mta.info/","public_transport_pass",{kind:"public",coverage:"city_or_region"});
add("US","ADT","https://www.adt.com/","home_security");
add("US","Public Storage","https://www.publicstorage.com/","storage_rental");
add("US","HelloFresh","https://www.hellofresh.com/","meal_grocery_subscription");
add("US","Costco","https://www.costco.com/","retail_warehouse_membership");

// United Kingdom and Ireland.
for (const [n,u,c,v] of [["EE","https://ee.co.uk/",["mobile_postpaid","broadband"],true],["O2","https://www.o2.co.uk/","mobile_postpaid",true],["Vodafone UK","https://www.vodafone.co.uk/",["mobile_postpaid","broadband"],true],["Three UK","https://www.three.co.uk/","mobile_postpaid",true],["BT","https://www.bt.com/",["broadband","live_tv_cable_dth"],false],["Sky UK","https://www.sky.com/",["broadband","live_tv_cable_dth"],false],["Virgin Media","https://www.virginmedia.com/",["broadband","live_tv_cable_dth"],false],["TalkTalk","https://www.talktalk.co.uk/","broadband",false]]) add("GB",n,u,c,{verified:v,sourceKey:"telecom"});
for (const [n,u] of [["British Gas","https://www.britishgas.co.uk/"],["Octopus Energy","https://octopus.energy/"],["EDF Energy","https://www.edfenergy.com/"],["E.ON Next","https://www.eonnext.com/"],["OVO Energy","https://www.ovoenergy.com/"],["ScottishPower","https://www.scottishpower.co.uk/"]]) add("GB",n,u,["electricity","gas_lpg"],{verified:true,sourceKey:"energy"});
add("GB","Thames Water","https://www.thameswater.co.uk/","water_sewer",{coverage:"region"});
add("GB","TV Licensing","https://www.tvlicensing.co.uk/","public_broadcast_licence",{kind:"government_or_authority",coverage:"national"});
add("GB","Transport for London","https://tfl.gov.uk/","public_transport_pass",{kind:"public",coverage:"city"});
add("GB","The AA","https://www.theaa.com/","roadside_assistance"); add("GB","RAC","https://www.rac.co.uk/","roadside_assistance");
add("GB","RingGo","https://ringgo.co.uk/","parking"); add("GB","Pod Point","https://pod-point.com/","ev_charging");

for (const [n,u,c,v] of [["eir","https://www.eir.ie/",["mobile_postpaid","broadband"],true],["Vodafone Ireland","https://n.vodafone.ie/",["mobile_postpaid","broadband"],true],["Three Ireland","https://www.three.ie/","mobile_postpaid",true],["Virgin Media Ireland","https://www.virginmedia.ie/","broadband",true],["Sky Ireland","https://www.sky.com/ie",["broadband","live_tv_cable_dth"],true]]) add("IE",n,u,c,{verified:v,sourceKey:"telecom"});
for (const [n,u] of [["Electric Ireland","https://www.electricireland.ie/"],["Bord Gáis Energy","https://www.bordgaisenergy.ie/"],["SSE Airtricity","https://www.sseairtricity.com/ie/home/"],["Energia","https://www.energia.ie/"],["Flogas Ireland","https://www.flogas.ie/"]]) add("IE",n,u,["electricity","gas_lpg"],{verified:true,sourceKey:"energy"});
add("IE","An Post TV Licence","https://www.tvlicence.ie/","public_broadcast_licence",{kind:"government_or_authority"});
add("IE","TFI Leap Card","https://about.leapcard.ie/","public_transport_pass",{kind:"public"}); add("IE","eFlow","https://www.eflow.ie/","tolls_fastag",{kind:"public_or_private"}); add("IE","AA Ireland","https://www.theaa.ie/","roadside_assistance");

// Continental Europe.
for (const [n,u,c] of [["Deutsche Telekom","https://www.telekom.de/",["mobile_postpaid","broadband"]],["Vodafone Germany","https://www.vodafone.de/",["mobile_postpaid","broadband"]],["O2 Germany","https://www.o2online.de/",["mobile_postpaid","broadband"]],["1&1","https://www.1und1.de/",["mobile_postpaid","broadband"]]]) add("DE",n,u,c,{sourceKey:"telecom"});
for (const [n,u] of [["E.ON Germany","https://www.eon.de/"],["Vattenfall Germany","https://www.vattenfall.de/"],["EnBW","https://www.enbw.com/"],["EWE","https://www.ewe.de/"]]) add("DE",n,u,["electricity","gas_lpg"],{sourceKey:"energy"});
add("DE","Deutschlandticket","https://www.bahn.de/angebot/regio/deutschland-ticket","public_transport_pass",{kind:"public_or_private"}); add("DE","Rundfunkbeitrag","https://www.rundfunkbeitrag.de/","public_broadcast_licence",{kind:"government_or_authority"}); add("DE","ADAC","https://www.adac.de/","roadside_assistance"); add("DE","IONITY","https://ionity.eu/","ev_charging");

for (const [n,u,c] of [["Orange France","https://www.orange.fr/",["mobile_postpaid","broadband"]],["SFR","https://www.sfr.fr/",["mobile_postpaid","broadband"]],["Bouygues Telecom","https://www.bouyguestelecom.fr/",["mobile_postpaid","broadband"]],["Free","https://www.free.fr/",["mobile_postpaid","broadband"]]]) add("FR",n,u,c);
for (const [n,u] of [["EDF","https://www.edf.fr/"],["Engie France","https://particuliers.engie.fr/"],["TotalEnergies France","https://www.totalenergies.fr/"],["Octopus Energy France","https://octopusenergy.fr/"]]) add("FR",n,u,["electricity","gas_lpg"],{verified:true,sourceKey:"energy"});
add("FR","Veolia Eau","https://www.service.eau.veolia.fr/","water_sewer",{coverage:"region"}); add("FR","Île-de-France Mobilités","https://www.iledefrance-mobilites.fr/","public_transport_pass",{kind:"public",coverage:"region"}); add("FR","Ulys","https://ulys.com/","tolls_fastag"); add("FR","Chargemap Pass","https://chargemap.com/pass","ev_charging"); add("FR","MAIF","https://www.maif.fr/",["vehicle_insurance","home_renter_insurance"]);

for (const [n,u,c,v] of [["Movistar","https://www.movistar.es/",["mobile_postpaid","broadband","live_tv_cable_dth"],true],["Orange Spain","https://www.orange.es/",["mobile_postpaid","broadband"],true],["Vodafone Spain","https://www.vodafone.es/",["mobile_postpaid","broadband"],true],["DIGI Spain","https://www.digimobil.es/",["mobile_postpaid","broadband"],true],["MásMóvil","https://www.masmovil.es/",["mobile_postpaid","broadband"],true]]) add("ES",n,u,c,{verified:v,sourceKey:"telecom"});
for (const [n,u] of [["Endesa","https://www.endesa.com/"],["Iberdrola","https://www.iberdrola.es/"],["Naturgy","https://www.naturgy.es/"],["Repsol Luz y Gas","https://www.repsol.es/particulares/hogar/luz-y-gas/"]]) add("ES",n,u,["electricity","gas_lpg"],{sourceKey:"energy"});
add("ES","Canal de Isabel II","https://www.canaldeisabelsegunda.es/","water_sewer",{kind:"public",coverage:"region"}); add("ES","Renfe","https://www.renfe.com/","public_transport_pass",{kind:"public"}); add("ES","Bip&Drive","https://www.bipdrive.com/","tolls_fastag"); add("ES","Sanitas","https://www.sanitas.es/","health_insurance"); add("ES","MAPFRE Spain","https://www.mapfre.es/",["vehicle_insurance","home_renter_insurance"]);

for (const [n,u,c,v] of [["TIM","https://www.tim.it/",["mobile_postpaid","broadband"],true],["Vodafone Italy","https://www.vodafone.it/",["mobile_postpaid","broadband"],true],["WindTre","https://www.windtre.it/",["mobile_postpaid","broadband"],true],["Iliad Italy","https://www.iliad.it/",["mobile_postpaid","broadband"],true],["Fastweb","https://www.fastweb.it/",["mobile_postpaid","broadband"],true]]) add("IT",n,u,c,{verified:v,sourceKey:"telecom"});
for (const [n,u] of [["Enel Energia","https://www.enel.it/"],["Eni Plenitude","https://eniplenitude.com/"],["Edison Energia","https://www.edisonenergia.it/"],["Hera Comm","https://www.gruppohera.it/"]]) add("IT",n,u,["electricity","gas_lpg"]);
add("IT","Acea Ato 2","https://www.gruppo.acea.it/","water_sewer",{coverage:"region"}); add("IT","Trenitalia","https://www.trenitalia.com/","public_transport_pass",{kind:"public_or_private"}); add("IT","Telepass","https://www.telepass.com/","tolls_fastag"); add("IT","Generali Italia","https://www.generali.it/",["vehicle_insurance","home_renter_insurance","life_disability_insurance"]);

for (const [n,u,c,v] of [["KPN","https://www.kpn.com/",["mobile_postpaid","broadband"],true],["VodafoneZiggo","https://www.vodafoneziggo.nl/",["mobile_postpaid","broadband","live_tv_cable_dth"],true],["Odido","https://www.odido.nl/",["mobile_postpaid","broadband"],true],["DELTA","https://www.delta.nl/","broadband",true],["Caiway","https://www.caiway.nl/","broadband",true]]) add("NL",n,u,c,{verified:v,sourceKey:"telecom"});
for (const [n,u] of [["Eneco","https://www.eneco.nl/"],["Vattenfall Netherlands","https://www.vattenfall.nl/"],["Essent","https://www.essent.nl/"],["Greenchoice","https://www.greenchoice.nl/"]]) add("NL",n,u,["electricity","gas_lpg"]);
add("NL","Vitens","https://www.vitens.nl/","water_sewer",{coverage:"region"}); add("NL","NS","https://www.ns.nl/","public_transport_pass",{kind:"public_or_private"}); add("NL","ANWB","https://www.anwb.nl/",["roadside_assistance","vehicle_insurance"]); add("NL","CZ","https://www.cz.nl/","health_insurance"); add("NL","Zilveren Kruis","https://www.zilverenkruis.nl/","health_insurance");

// Nordics.
for (const [n,u] of [["Telia Sweden","https://www.telia.se/"],["Tele2 Sweden","https://www.tele2.se/"],["Telenor Sweden","https://www.telenor.se/"],["Tre Sweden","https://www.tre.se/"]]) add("SE",n,u,["mobile_postpaid","broadband"],{verified:true,sourceKey:"telecom"});
for (const [n,u] of [["Vattenfall Sweden","https://www.vattenfall.se/"],["Fortum Sweden","https://www.fortum.se/"],["E.ON Sweden","https://www.eon.se/"]]) add("SE",n,u,"electricity",{verified:true,sourceKey:"energy"});
add("SE","Stockholm Exergi","https://www.stockholmexergi.se/","district_heating",{coverage:"city"}); add("SE","SL","https://sl.se/","public_transport_pass",{kind:"public",coverage:"region"}); add("SE","SJ","https://www.sj.se/","public_transport_pass",{kind:"public_or_private"}); add("SE","Folksam","https://www.folksam.se/",["vehicle_insurance","home_renter_insurance"]); add("SE","EasyPark","https://www.easypark.com/sv-se","parking");

for (const [n,u] of [["Telenor Norway","https://www.telenor.no/"],["Telia Norway","https://www.telia.no/"],["ice Norway","https://www.ice.no/"]]) add("NO",n,u,["mobile_postpaid","broadband"],{verified:true,sourceKey:"telecom"});
add("NO","Altibox","https://www.altibox.no/","broadband"); add("NO","Fjordkraft","https://www.fjordkraft.no/","electricity"); add("NO","Tibber","https://tibber.com/no","electricity"); add("NO","Fortum Norway","https://www.fortum.com/no","electricity"); add("NO","Hafslund Celsio","https://www.celsio.no/","district_heating",{coverage:"city"}); add("NO","Ruter","https://ruter.no/","public_transport_pass",{kind:"public",coverage:"region"}); add("NO","Vy","https://www.vy.no/","public_transport_pass",{kind:"public_or_private"}); add("NO","AutoPASS","https://www.autopass.no/","tolls_fastag",{kind:"public_or_private"}); add("NO","Gjensidige","https://www.gjensidige.no/",["vehicle_insurance","home_renter_insurance","health_insurance"]);

for (const [n,u,c] of [["YouSee","https://yousee.dk/",["mobile_postpaid","broadband","live_tv_cable_dth"]],["Telenor Denmark","https://www.telenor.dk/",["mobile_postpaid","broadband"]],["3 Denmark","https://www.3.dk/","mobile_postpaid"],["Norlys","https://norlys.dk/",["broadband","electricity"]]]) add("DK",n,u,c);
for (const [n,u] of [["Andel Energi","https://andelenergi.dk/"],["OK","https://www.ok.dk/privat/el"],["EWII","https://www.ewii.dk/"]]) add("DK",n,u,"electricity"); add("DK","HOFOR","https://www.hofor.dk/",["water_sewer","district_heating"],{kind:"public_or_private",coverage:"city"}); add("DK","DSB","https://www.dsb.dk/","public_transport_pass",{kind:"public_or_private"}); add("DK","Rejsekort","https://www.rejsekort.dk/","public_transport_pass",{kind:"public_or_private"}); add("DK","BroBizz","https://brobizz.com/","tolls_fastag"); add("DK","Falck","https://www.falck.dk/","roadside_assistance"); add("DK","Tryg","https://tryg.dk/",["vehicle_insurance","home_renter_insurance"]);

for (const [n,u] of [["Elisa","https://elisa.fi/"],["DNA","https://www.dna.fi/"],["Telia Finland","https://www.telia.fi/"]]) add("FI",n,u,["mobile_postpaid","broadband"],{verified:true,sourceKey:"telecom"});
for (const [n,u] of [["Fortum Finland","https://www.fortum.fi/"],["Helen","https://www.helen.fi/"],["Väre","https://vare.fi/"]]) add("FI",n,u,"electricity"); add("FI","Caruna","https://caruna.fi/","electricity",{notes:"Electricity distribution charge rather than retail energy supply; keep as a separately detectable biller."}); add("FI","HSY","https://www.hsy.fi/",["water_sewer","waste_recycling"],{kind:"public",coverage:"region"}); add("FI","HSL","https://www.hsl.fi/","public_transport_pass",{kind:"public",coverage:"region"}); add("FI","VR","https://www.vr.fi/","public_transport_pass",{kind:"public_or_private"}); add("FI","If Finland","https://www.if.fi/",["vehicle_insurance","home_renter_insurance"]); add("FI","OP Insurance","https://www.op.fi/",["vehicle_insurance","home_renter_insurance","health_insurance"]);

// Canada, Australia and New Zealand.
for (const [n,u,c,v] of [["Bell","https://www.bell.ca/",["mobile_postpaid","broadband","live_tv_cable_dth"],true],["Rogers","https://www.rogers.com/",["mobile_postpaid","broadband","live_tv_cable_dth"],true],["TELUS","https://www.telus.com/",["mobile_postpaid","broadband","live_tv_cable_dth"],true],["Videotron","https://www.videotron.com/",["mobile_postpaid","broadband","live_tv_cable_dth"],false],["SaskTel","https://www.sasktel.com/",["mobile_postpaid","broadband"],false]]) add("CA",n,u,c,{verified:v,sourceKey:"telecom",coverage:v?"national_or_major_region":"province_or_region"});
for (const [n,u,c] of [["Hydro-Québec","https://www.hydroquebec.com/","electricity"],["BC Hydro","https://www.bchydro.com/","electricity"],["Toronto Hydro","https://www.torontohydro.com/","electricity"],["Enbridge Gas","https://www.enbridgegas.com/","gas_lpg"],["FortisBC","https://www.fortisbc.com/",["electricity","gas_lpg"]]]) add("CA",n,u,c,{kind:"public_or_private",coverage:"province_or_city"});
add("CA","PRESTO","https://www.prestocard.ca/","public_transport_pass",{kind:"public_or_private",coverage:"region"}); add("CA","TransLink","https://www.translink.ca/","public_transport_pass",{kind:"public",coverage:"region"}); add("CA","407 ETR","https://www.407etr.com/","tolls_fastag",{coverage:"region"}); add("CA","CAA","https://www.caa.ca/","roadside_assistance",{coverage:"federation_of_regional_clubs"}); add("CA","Manulife","https://www.manulife.ca/",["health_insurance","life_disability_insurance"]); add("CA","Sun Life Canada","https://www.sunlife.ca/",["health_insurance","life_disability_insurance"]); add("CA","GoodLife Fitness","https://www.goodlifefitness.com/","fitness_membership");

for (const [n,u,c,v] of [["Telstra","https://www.telstra.com.au/",["mobile_postpaid","broadband"],true],["Optus","https://www.optus.com.au/",["mobile_postpaid","broadband"],true],["Vodafone Australia","https://www.vodafone.com.au/","mobile_postpaid",true],["TPG","https://www.tpg.com.au/","broadband",true],["Aussie Broadband","https://www.aussiebroadband.com.au/","broadband",false]]) add("AU",n,u,c,{verified:v,sourceKey:"telecom"});
for (const [n,u] of [["AGL","https://www.agl.com.au/"],["Origin Energy","https://www.originenergy.com.au/"],["EnergyAustralia","https://www.energyaustralia.com.au/"],["Ergon Energy Retail","https://www.ergon.com.au/retail"],["Red Energy","https://www.redenergy.com.au/"]]) add("AU",n,u,["electricity","gas_lpg"],{verified:["AGL","Origin Energy","EnergyAustralia","Ergon Energy Retail"].includes(n),sourceKey:"energy",coverage:"state_or_region"});
add("AU","Sydney Water","https://www.sydneywater.com.au/","water_sewer",{kind:"public",coverage:"region"}); add("AU","Yarra Valley Water","https://www.yvw.com.au/","water_sewer",{kind:"public",coverage:"region"}); add("AU","Linkt","https://www.linkt.com.au/","tolls_fastag"); add("AU","Opal","https://transportnsw.info/tickets-opal","public_transport_pass",{kind:"public",coverage:"state_or_region"}); add("AU","NRMA","https://www.mynrma.com.au/",["roadside_assistance","vehicle_insurance"]); add("AU","Bupa Australia","https://www.bupa.com.au/","health_insurance"); add("AU","Medibank","https://www.medibank.com.au/","health_insurance");

for (const [n,u,c,v] of [["Spark","https://www.spark.co.nz/",["mobile_postpaid","broadband"],true],["One NZ","https://one.nz/",["mobile_postpaid","broadband"],true],["2degrees","https://www.2degrees.nz/",["mobile_postpaid","broadband"],true],["Skinny","https://www.skinny.co.nz/",["mobile_prepaid_auto","broadband"],true],["Sky Broadband NZ","https://www.sky.co.nz/broadband","broadband",true]]) add("NZ",n,u,c,{verified:v,sourceKey:v?"telecom":"utilities"});
for (const [n,u] of [["Genesis Energy","https://www.genesisenergy.co.nz/"],["Mercury","https://www.mercury.co.nz/"],["Meridian Energy","https://www.meridianenergy.co.nz/"],["Contact Energy","https://contact.co.nz/"],["Nova Energy","https://www.novaenergy.co.nz/"]]) add("NZ",n,u,["electricity","gas_lpg"],{verified:["Genesis Energy","Mercury","Meridian Energy"].includes(n),sourceKey:["Genesis Energy","Mercury","Meridian Energy"].includes(n)?"energy":"utilities"});
add("NZ","Auckland Transport","https://at.govt.nz/","public_transport_pass",{kind:"public",coverage:"city"}); add("NZ","Snapper","https://www.snapper.co.nz/","public_transport_pass",{coverage:"city"}); add("NZ","Southern Cross Health Insurance","https://www.southerncross.co.nz/","health_insurance"); add("NZ","AA New Zealand","https://www.aa.co.nz/","roadside_assistance"); add("NZ","Tower Insurance","https://www.tower.co.nz/",["vehicle_insurance","home_renter_insurance"]); add("NZ","Les Mills New Zealand","https://www.lesmills.co.nz/","fitness_membership");

// Singapore, Japan, South Korea, UAE.
for (const [n,u] of [["Singtel","https://www.singtel.com/"],["StarHub","https://www.starhub.com/"],["M1","https://www.m1.com.sg/"],["SIMBA","https://simba.sg/"]]) add("SG",n,u,["mobile_postpaid","broadband"]);
add("SG","SP Services","https://www.spgroup.com.sg/","electricity",{verified:true,sourceKey:"energy",kind:"public_or_private",notes:"SP Services is the market support and billing provider; distinguish it from the selected electricity retailer."});
for (const [n,u] of [["Keppel Electric","https://www.keppeldhcs.com/"],["Sembcorp Power","https://www.sembcorppower.com/"],["Senoko Energy","https://www.senokoenergy.com/"],["Geneco","https://www.geneco.sg/"],["Tuas Power","https://www.tuaspower.com.sg/"],["PacificLight","https://www.pacificlight.com.sg/"]]) add("SG",n,u,"electricity",{verified:true,sourceKey:"energy"});
add("SG","PUB Singapore","https://www.pub.gov.sg/","water_sewer",{kind:"public"}); add("SG","SimplyGo","https://www.simplygo.com.sg/","public_transport_pass",{kind:"public_or_private"}); add("SG","Income Insurance","https://www.income.com.sg/",["health_insurance","life_disability_insurance","vehicle_insurance"]); add("SG","Great Eastern Singapore","https://www.greateasternlife.com/sg/en/",["health_insurance","life_disability_insurance"]); add("SG","Charge+","https://www.chargeplus.com/","ev_charging");

for (const [n,u] of [["NTT Docomo","https://www.docomo.ne.jp/"],["au (KDDI)","https://www.au.com/"],["SoftBank","https://www.softbank.jp/"],["Rakuten Mobile","https://network.mobile.rakuten.co.jp/"]]) add("JP",n,u,"mobile_postpaid",{verified:true,sourceKey:"telecom"});
add("JP","NTT East FLET'S","https://flets.com/","broadband"); add("JP","SoftBank Hikari","https://www.softbank.jp/internet/sbhikari/","broadband");
for (const [n,u,c] of [["TEPCO Energy Partner","https://www.tepco.co.jp/ep/",["electricity","gas_lpg"]],["Kansai Electric Power","https://kepco.jp/",["electricity","gas_lpg"]],["Chubu Electric Power Miraiz","https://miraiz.chuden.co.jp/",["electricity","gas_lpg"]],["Tokyo Gas","https://home.tokyo-gas.co.jp/","gas_lpg"],["Osaka Gas","https://home.osakagas.co.jp/","gas_lpg"]]) add("JP",n,u,c,{sourceKey:"energy",coverage:"region"});
add("JP","JR East","https://www.jreast.co.jp/","public_transport_pass",{kind:"public_or_private",coverage:"region"}); add("JP","NHK receiving fee","https://www.nhk-cs.jp/jushinryo/","public_broadcast_licence",{kind:"government_or_authority"}); add("JP","Tokio Marine & Nichido","https://www.tokiomarine-nichido.co.jp/",["vehicle_insurance","home_renter_insurance"]); add("JP","Sompo Japan","https://www.sompo-japan.co.jp/",["vehicle_insurance","home_renter_insurance"]); add("JP","ENEOS Charge Plus","https://www.eneos-chargeplus.com/","ev_charging");

for (const [n,u,c] of [["SK Telecom","https://www.sktelecom.com/","mobile_postpaid"],["KT","https://www.kt.com/",["mobile_postpaid","broadband"]],["LG U+","https://www.lguplus.com/",["mobile_postpaid","broadband"]],["SK Broadband","https://www.skbroadband.com/","broadband"]]) add("KR",n,u,c,{verified:true,sourceKey:"telecom"});
add("KR","KEPCO","https://home.kepco.co.kr/","electricity",{kind:"public_or_private"});
for (const [n,u] of [["Seoul City Gas","https://www.seoulgas.co.kr/"],["Samchully","https://www.samchully.co.kr/"],["Busan City Gas","https://www.skens.com/"],["Kiturami Energy","https://www.kituramienergy.co.kr/"]]) add("KR",n,u,"gas_lpg",{verified:true,sourceKey:"gas",coverage:"city_or_region"});
add("KR","T-money","https://www.t-money.co.kr/","public_transport_pass"); add("KR","Korea Expressway Hi-Pass","https://www.ex.co.kr/","tolls_fastag",{kind:"public_or_private"}); add("KR","Samsung Fire & Marine","https://www.samsungfire.com/",["vehicle_insurance","health_insurance"]); add("KR","Hyundai Marine & Fire","https://www.hi.co.kr/",["vehicle_insurance","health_insurance"]); add("KR","National Health Insurance Service","https://www.nhis.or.kr/","health_insurance",{kind:"government_or_authority"});

for (const [n,u] of [["e& UAE","https://www.etisalat.ae/"],["du","https://www.du.ae/"]]) add("AE",n,u,["mobile_postpaid","broadband"],{verified:true,sourceKey:"telecom"});
for (const [n,u,c] of [["DEWA","https://www.dewa.gov.ae/",["electricity","water_sewer"]],["TAQA Distribution","https://www.taqadistribution.com/",["electricity","water_sewer"]],["EtihadWE","https://etihadwe.ae/",["electricity","water_sewer"]],["SEWA","https://www.sewa.gov.ae/",["electricity","water_sewer"]]]) add("AE",n,u,c,{verified:true,sourceKey:"utilities",kind:"public_or_private",coverage:"emirate"});
add("AE","Empower","https://www.empower.ae/","district_heating",{notes:"District cooling recurring bill; mapped to shared-energy category pending a dedicated district-cooling subtype."}); add("AE","Tabreed","https://www.tabreed.ae/","district_heating",{notes:"District cooling recurring bill; mapped to shared-energy category pending a dedicated district-cooling subtype."}); add("AE","Salik","https://www.salik.ae/","tolls_fastag",{kind:"public_or_private",coverage:"emirate"}); add("AE","Darb","https://darb.itc.gov.ae/","tolls_fastag",{kind:"public",coverage:"emirate"}); add("AE","RTA Dubai parking","https://www.rta.ae/","parking",{kind:"public",coverage:"emirate"}); add("AE","Daman","https://www.damanhealth.ae/","health_insurance"); add("AE","ADNIC","https://www.adnic.ae/",["health_insurance","vehicle_insurance"]); add("AE","GIG Gulf","https://www.giggulf.ae/",["health_insurance","vehicle_insurance","home_renter_insurance"]);

const templates = [
  ["rent","Rent or board","all","week|two_weeks|month","User-entered landlord, property manager, or housing authority"],
  ["mortgage","Mortgage payment","all","two_weeks|month","User-entered lender; avoid treating transfers between owned accounts as spend"],
  ["hoa_condo_society","HOA, condo, society or strata fees","all","month|quarter|year","Local association names are too fragmented for a global provider catalog"],
  ["property_tax_rates","Property tax, council tax and municipal rates","all","month|quarter|half_year|year","Authority is address-dependent; localize label by market"],
  ["home_services","Cleaning, lawn, snow and domestic services","all","week|two_weeks|month|season","Usually a local company or person-to-person payee"],
  ["vehicle_registration_tax","Vehicle registration, road tax and inspection","all","month|quarter|half_year|year","Government authority and cadence vary by jurisdiction"],
  ["vehicle_lease_loan","Vehicle lease or loan","all","two_weeks|month","User-entered lender; contractual payment rather than cancellable subscription"],
  ["personal_student_loan","Personal, student and education loans","all","week|two_weeks|month","User-entered lender or government loan account"],
  ["credit_card_fee","Credit card annual or monthly fee","all","month|year","Provider may be matched to a bank, but fee tracking should remain a generic template"],
  ["bank_account_fee","Bank account and financial service fees","all","month|quarter|year","Bank catalog can be added later without hard-coding every account product"],
  ["investment_contribution","Investment, pension and savings contribution","all","week|two_weeks|month","Contribution, not spending; keep separate in analytics"],
  ["bnpl_installment","Buy-now-pay-later installment","all","week|two_weeks|month","Finite payment schedule; merchant and provider may both appear"],
  ["tuition_school_fees","Tuition, school and education fees","all","month|term|semester|year","School names are highly local and change often"],
  ["childcare","Childcare and after-school care","all","week|month|term","Local provider or government scheme"],
  ["kids_activities","Children's classes and activities","all","week|month|term","Prefer user-entered merchant with category suggestions"],
  ["personal_care_service","Beauty, grooming, laundry and recurring care","all","week|month","Local merchant; no scalable global brand list"],
  ["pet_services","Pet care membership and recurring services","all","week|month|year","Local vet, groomer, walker, or food plan"],
  ["clubs_associations","Clubs, unions and professional associations","all","month|quarter|year","Thousands of local or occupation-specific bodies"],
  ["donations_dues","Recurring donations and religious dues","all","week|month|quarter|year","Sensitive and often local; neutral user-defined label recommended"],
  ["tax_installments","Income, municipal and other tax installments","all","month|quarter|year","Use government-obligation reminders, not subscription cancellation framing"],
  ["licences_permits","Licences, permits and professional renewals","all","year|multi_year","Jurisdiction-specific authority and renewal date"],
  ["court_support_payments","Child support, maintenance and court-ordered payments","all","week|two_weeks|month","Highly sensitive; neutral private labels and on-device processing"],
];

function csvEscape(value) {
  const text = value == null ? "" : String(value);
  return `"${text.replace(/"/g, '""')}"`;
}
function toCsv(rows, columns) {
  return [columns.map(csvEscape).join(","), ...rows.map(r => columns.map(c => csvEscape(r[c])).join(","))].join("\n") + "\n";
}

const providerColumns = ["candidate_id","country","country_code","display_name","category_id","category","provider_kind","coverage_scope","service_model","common_cadence","official_url","evidence_url","availability_status","confidence","verified_date","catalog_strategy","logo_status","logo_rights_status","notes"];
const templateRows = templates.map(([category_id,display_name,markets,common_cadence,notes]) => ({template_id:`template-${category_id.replace(/_/g,"-")}`,category_id,display_name,markets,common_cadence,catalog_strategy:"generic_template",provider_required:"no",logo_required:"no",verified_date:"2026-10-25",notes}));
const templateColumns = ["template_id","category_id","display_name","markets","common_cadence","catalog_strategy","provider_required","logo_required","verified_date","notes"];

function matrix(rows, columns) { return [columns, ...rows.map(r => columns.map(c => r[c] ?? ""))]; }
function styleSheet(sheet, rowCount, colCount, titleCols = 5) {
  sheet.showGridLines = false;
  sheet.freezePanes.freezeRows(2);
  sheet.getRangeByIndexes(0,0,1,colCount).format = { fill: "#172554", font: { bold: true, color: "#FFFFFF", size: 14 }, rowHeight: 28, verticalAlignment: "center" };
  sheet.getRangeByIndexes(1,0,1,colCount).format = { fill: "#1E3A8A", font: { bold: true, color: "#FFFFFF" }, wrapText: true, rowHeight: 34, verticalAlignment: "center" };
  const data = sheet.getRangeByIndexes(2,0,Math.max(1,rowCount),colCount);
  data.format = { font: { color: "#1F2937", size: 10 }, verticalAlignment: "top", wrapText: true, borders: { preset: "all", style: "thin", color: "#E5E7EB" } };
  sheet.getRangeByIndexes(0,0,rowCount+2,Math.min(titleCols,colCount)).format.autofitColumns();
}

async function inspectExisting() {
  const input = await FileBlob.load(workbookPath);
  const workbook = await SpreadsheetFile.importXlsx(input);
  const inspect = await workbook.inspect({kind:"workbook,sheet,table",maxChars:7000,tableMaxRows:4,tableMaxCols:6});
  await fs.writeFile(path.join(reviewDir,"provider_directory_before.inspect.ndjson"), inspect.ndjson || String(inspect));
  const preview = await workbook.render({sheetName:"Market priorities",autoCrop:"all",scale:1,format:"png"});
  await fs.writeFile(path.join(reviewDir,"provider_directory_before.png"),new Uint8Array(await preview.arrayBuffer()));
}

async function build() {
  providers.sort((a,b) => a.country_code.localeCompare(b.country_code) || a.category.localeCompare(b.category) || a.display_name.localeCompare(b.display_name));
  await fs.writeFile(path.join(researchDir,"recurring_provider_candidates.csv"),toCsv(providers,providerColumns));
  await fs.writeFile(path.join(researchDir,"recurring_templates.csv"),toCsv(templateRows,templateColumns));

  const marketCounts = Object.keys(countries).map(code => ({code,country:countries[code],rows:providers.filter(r=>r.country_code===code).length,brands:new Set(providers.filter(r=>r.country_code===code).map(r=>r.display_name)).size,categories:new Set(providers.filter(r=>r.country_code===code).map(r=>r.category_id)).size}));
  const verified = providers.filter(r=>r.availability_status==="active_verified").length;
  const report = `# Recurring Provider Directory\n\nVerified: 25 October 2026\n\nThis is a curated first-release discovery directory, not an exhaustive registry of every local utility, insurer, school, municipality, or merchant. It extends the existing digital-subscription catalog into telecom, utilities, insurance, transport, housing-adjacent and membership billers while keeping generic obligations separate.\n\n## Summary\n\n- ${providers.length} provider-country-category candidate rows\n- ${new Set(providers.map(r=>r.display_name)).size} distinct provider display names\n- 20 supported markets\n- ${new Set(providers.map(r=>r.category_id)).size} covered named-provider categories\n- ${verified} rows directly supported by the cited current regulator, public directory, or market source\n- ${providers.length-verified} rows retained in the final-QA queue\n- ${templateRows.length} generic recurring templates for fragmented or sensitive payees\n- No prices or bank-statement aliases guessed\n- Logo collection is deliberately pending for these new candidates; every row carries trademark review status\n\n## Market coverage\n\n| Code | Market | Candidate rows | Distinct brands | Categories |\n|---|---|---:|---:|---:|\n${marketCounts.map(m=>`| ${m.code} | ${m.country} | ${m.rows} | ${m.brands} | ${m.categories} |`).join("\n")}\n\n## Inclusion rules\n\n1. Prefer providers named by a current regulator, government directory, public billing network, or official market participant list.\n2. Add well-established national or major-regional providers as active_needs_final_qa when the market source did not name them directly.\n3. Keep one row per provider, market, and category so search relevance and category filtering remain explicit.\n4. Keep rent, loans, taxes, school fees, childcare, local services, permits, court payments and similar obligations as generic templates.\n5. Do not infer merchant aliases from brand names. Statement descriptors require provider documentation or privacy-safe user-confirmed evidence.\n6. Treat logos as a separate rights-reviewed asset workflow. logo_pending_collection is not a production-ready logo.\n\n## Product recommendation\n\nBundle only rows promoted to active_verified after final QA. Ship the remaining rows behind a review flag or exclude them from the first catalog release. Search should rank the user's country first, then globally recognized services, and always allow a custom entry when no provider matches.\n`;
  await fs.writeFile(path.join(researchDir,"PROVIDER_RESEARCH.md"),report);

  const input = await FileBlob.load(workbookPath);
  const workbook = await SpreadsheetFile.importXlsx(input);
  const providerSheet = workbook.worksheets.add("Provider candidates");
  providerSheet.getRange("A1:S1").values = [[`Recurring provider candidates — ${providers.length} rows across 20 markets`,...Array(18).fill("")]];
  providerSheet.getRange("A2:S"+(providers.length+2)).values = matrix(providers,providerColumns);
  styleSheet(providerSheet,providers.length,providerColumns.length,6);
  providerSheet.getRange("A:A").format.columnWidth = 28; providerSheet.getRange("B:B").format.columnWidth = 18;
  providerSheet.getRange("C:C").format.columnWidth = 8; providerSheet.getRange("D:D").format.columnWidth = 24;
  providerSheet.getRange("E:F").format.columnWidth = 24; providerSheet.getRange("G:J").format.columnWidth = 18;
  providerSheet.getRange("K:L").format.columnWidth = 42; providerSheet.getRange("M:R").format.columnWidth = 20;
  providerSheet.getRange("S:S").format.columnWidth = 48;
  providerSheet.tables.add(`A2:S${providers.length+2}`,true,"ProviderCandidatesTable").style = "TableStyleMedium2";
  providerSheet.tabColor = "#2563EB";

  const templateSheet = workbook.worksheets.add("Generic templates");
  templateSheet.getRange("A1:J1").values = [[`Generic recurring templates — ${templateRows.length} categories`,...Array(9).fill("")]];
  templateSheet.getRange("A2:J"+(templateRows.length+2)).values = matrix(templateRows,templateColumns);
  styleSheet(templateSheet,templateRows.length,templateColumns.length,4);
  templateSheet.getRange("A:C").format.columnWidth = 28; templateSheet.getRange("D:I").format.columnWidth = 18; templateSheet.getRange("J:J").format.columnWidth = 62;
  templateSheet.tables.add(`A2:J${templateRows.length+2}`,true,"GenericTemplatesTable").style = "TableStyleMedium4";
  templateSheet.tabColor = "#0F766E";

  workbook.recalculate();
  const inspect = await workbook.inspect({kind:"sheet,table,formula",maxChars:9000,tableMaxRows:5,tableMaxCols:8,options:{maxResults:100}});
  await fs.writeFile(path.join(reviewDir,"provider_directory_after.inspect.ndjson"), inspect.ndjson || String(inspect));
  const errors = await workbook.inspect({kind:"match",searchTerm:"#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A",options:{useRegex:true,maxResults:200},maxChars:5000});
  await fs.writeFile(path.join(reviewDir,"provider_directory_formula_errors.inspect.ndjson"), errors.ndjson || String(errors));
  for (const [sheetName,fileName,range] of [["Provider candidates","provider_candidates_preview.png","A1:S24"],["Generic templates","generic_templates_preview.png","A1:J24"]]) {
    const preview = await workbook.render({sheetName,range,scale:1,format:"png"});
    await fs.writeFile(path.join(reviewDir,fileName),new Uint8Array(await preview.arrayBuffer()));
  }
  const output = await SpreadsheetFile.exportXlsx(workbook);
  await output.save(workbookPath);

  const savedInput = await FileBlob.load(workbookPath);
  const saved = await SpreadsheetFile.importXlsx(savedInput);
  const savedInspect = await saved.inspect({kind:"sheet,table",maxChars:6000,tableMaxRows:3,tableMaxCols:5});
  await fs.writeFile(path.join(reviewDir,"provider_directory_saved.inspect.ndjson"),savedInspect.ndjson || String(savedInspect));
  console.log(JSON.stringify({providerRows:providers.length,distinctBrands:new Set(providers.map(r=>r.display_name)).size,verified,qa:providers.length-verified,templates:templateRows.length,markets:marketCounts},null,2));
}

if (process.argv.includes("--inspect")) await inspectExisting();
else await build();
