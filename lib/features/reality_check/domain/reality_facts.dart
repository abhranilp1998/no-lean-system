/// Offline library of sourced "reality check" facts. Research and every
/// number's source: docs/reality-check-research.md. Nothing here needs the
/// network; URLs are shown as text for him to look up later.
///
/// Tone: cold, specific, second person. No comfort lines, no insults, no
/// emojis, no helpline or emergency numbers. Danger signs point to his own
/// SOS contact, a doctor or a hospital.
library;

enum RealityCategory {
  body,
  sex,
  brain,
  danger,
  money,
  time,
  law,
  people,
  comeback,
}

extension RealityCategoryLabel on RealityCategory {
  String get label => switch (this) {
    RealityCategory.body => 'BODY, FAT & TEETH',
    RealityCategory.sex => 'SEX & HORMONES',
    RealityCategory.brain => 'BRAIN & MOOD',
    RealityCategory.danger => 'DANGER',
    RealityCategory.money => 'MONEY',
    RealityCategory.time => 'TIME',
    RealityCategory.law => 'LAW (INDIA)',
    RealityCategory.people => 'PEOPLE & SCALE',
    RealityCategory.comeback => 'WHAT YOU GET BACK',
  };
}

class FactSource {
  const FactSource(this.title, [this.url]);

  final String title;

  /// Null for facts computed only from his own on-device log.
  final String? url;
}

class RealityFact {
  const RealityFact({
    required this.id,
    required this.category,
    required this.text,
    required this.sources,
    this.template,
    this.notifyText,
    this.hard = false,
  });

  /// Stable id: stored in the rotation deck. Never reuse a retired id.
  final String id;
  final RealityCategory category;

  /// Shown when [template] can't be filled from his data.
  final String text;

  /// Personal version with `{token}` placeholders filled by RealityStats.
  /// Used only when every token has a value.
  final String? template;

  /// Substance-free wording for notifications. Facts without one are never
  /// sent as a notification.
  final String? notifyText;

  /// Picked first right after he logs a use.
  final bool hard;

  final List<FactSource> sources;
}

// Sources, one place each.
const _own = FactSource('Your own NO LEAN log (on this phone)');
const _fdaPc = FactSource(
  'FDA label: Promethazine HCl and Codeine Phosphate Oral Solution (2023)',
  'https://www.accessdata.fda.gov/drugsatfda_docs/label/2023/008306s035lbl.pdf',
);
const _fdaBox = FactSource(
  'FDA 2016: boxed warning for opioids, opioid cough products and benzodiazepines',
  'https://www.fda.gov/drugs/information-drug-class/new-safety-measures-announced-opioid-analgesics-prescription-opioid-cough-products-and',
);
const _indiaSugar = FactSource(
  'pH and Sugar Content of Commonly Prescribed Pediatric Liquid Medications: The Current Indian Scenario (2024)',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC11321808/',
);
const _who = FactSource(
  'WHO Guideline: sugars intake for adults and children (2015)',
  'https://www.who.int/news/item/04-03-2015-who-calls-on-countries-to-reduce-sugars-intake-among-adults-and-children',
);
const _hall = FactSource(
  'Hall KD. What is the required energy deficit per unit weight loss? Int J Obes 2008',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC2376744/',
);
const _sugarPull = FactSource(
  'Mysels & Sullivan. The relationship between opioid and sugar intake. J Opioid Manag 2010',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC3109725/',
);
const _constipation = FactSource(
  'Opioid-induced Constipation: A Review of Health-related Quality of Life (2020)',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC7473817/',
);
const _caries = FactSource(
  'Siu, Chu, Yip. Cough Syrup Addiction and Rampant Caries: A Report of Two Cases (2002)',
  'https://journals.sagepub.com/doi/10.1308/135576102322547520',
);
const _hkCough = FactSource(
  'Hospital Authority Hong Kong, Castle Peak Hospital: Cough mixture',
  'https://www3.ha.org.hk/cph/imh/en/mental-health-info/3/1/4/cough-mixture',
);
const _nidcr = FactSource(
  'NIDCR: The Tooth Decay Process',
  'https://www.nidcr.nih.gov/health-info/tooth-decay/more-info/tooth-decay-process',
);
const _apnea = FactSource(
  'Correa D et al. Chronic opioid use and central sleep apnea. Anesth Analg 2015',
  'https://pubmed.ncbi.nlm.nih.gov/25988636/',
);
const _nhsParacetamol = FactSource(
  'NHS: How and when to take paracetamol for adults',
  'https://www.nhs.uk/medicines/paracetamol-for-adults/how-and-when-to-take-paracetamol-for-adults/',
);
const _bawor = FactSource(
  'Bawor M et al. Testosterone suppression in opioid users: meta-analysis. Drug Alcohol Depend 2015',
  'https://pubmed.ncbi.nlm.nih.gov/25702934/',
);
const _cioe = FactSource(
  'Cioe PA et al. Erectile Dysfunction in Opioid Users (2010)',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC2951625/',
);
const _kallman = FactSource(
  'Kallman & Bäckryd. Opioid tapering and endocrine measures, 12-month study. Pain Reports 2024',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC11404959/',
);
const _scherrer = FactSource(
  'Scherrer JF et al. Prescription opioid analgesics increase the risk of depression. J Gen Intern Med 2014',
  'https://pubmed.ncbi.nlm.nih.gov/24165926/',
);
const _baldacchino = FactSource(
  'Baldacchino A et al. Neuropsychological consequences of chronic opioid use: meta-analysis (2012)',
  'https://pubmed.ncbi.nlm.nih.gov/22771335/',
);
const _crash = FactSource(
  'Chihuri & Li. Use of prescription opioids and motor vehicle crashes: a meta analysis (2017)',
  'https://pubmed.ncbi.nlm.nih.gov/29059534/',
);
const _mattoo = FactSource(
  'Mattoo SK et al. Abuse of codeine-containing cough syrups: a report from India. Addiction 1997',
  'https://pubmed.ncbi.nlm.nih.gov/9581010/',
);
const _mhra = FactSource(
  'MHRA Drug Safety Update: over-the-counter codeine',
  'https://www.gov.uk/drug-safety-update/over-the-counter-painkillers-containing-codeine-or-dihydrocodeine',
);
const _sun = FactSource(
  'Sun EC et al. Concurrent opioids and benzodiazepines and overdose. BMJ 2017',
  'https://www.bmj.com/content/356/bmj.j760',
);
const _nidaBenzo = FactSource(
  'NIDA: Benzodiazepines and Opioids',
  'https://nida.nih.gov/research-topics/opioids/benzodiazepines-opioids',
);
const _hhs = FactSource(
  'HHS Guide for Clinicians on Opioid Dosage Reduction or Discontinuation (2019)',
  'https://www.hhs.gov/system/files/Dosage_Reduction_Discontinuation.pdf',
);
const _binswanger = FactSource(
  'Binswanger IA et al. Release from Prison: A High Risk of Death. NEJM 2007',
  'https://www.nejm.org/doi/full/10.1056/NEJMsa064115',
);
const _fdaCodeine = FactSource(
  'FDA label: Codeine Sulfate (2025), ultra-rapid metabolism',
  'https://www.accessdata.fda.gov/drugsatfda_docs/label/2025/202245s012lbl.pdf',
);
const _degenhardt = FactSource(
  'Degenhardt L et al. Mortality among regular or dependent users of opioids. Addiction 2011',
  'https://pubmed.ncbi.nlm.nih.gov/21054613/',
);
const _cdcOverdose = FactSource(
  'CDC: Responding to an overdose',
  'https://www.cdc.gov/stop-overdose/response/index.html',
);
const _phensedyl = FactSource(
  'Phensedyl / Corex composition: codeine phosphate 10 mg + chlorpheniramine 4 mg per 5 ml (Practo)',
  'https://www.practo.com/medicine-info/phensedyl-syrup-47829',
);
const _hindu = FactSource(
  'The Hindu, 28 Aug 2025: MRP ₹190, sold at ₹350',
  'https://www.thehindu.com/news/cities/Hyderabad/excise-officials-seize-102-bottles-of-banned-cough-syrup-arrest-one/article69984464.ece',
);
const _bhaskar = FactSource(
  'Dainik Bhaskar investigation, Patna: printed ₹160, sold at ₹300',
  'https://www.bhaskarenglish.in/local/bihar/news/toxic-codeine-syrup-sold-openly-in-bihar-bhaskar-sting-exposes-illegal-supply-medical-stores-selling-without-prescription-136621316.html',
);
const _amarUjala = FactSource(
  'Amar Ujala, 4 Dec 2025: ₹140 bottle sold at ₹500–600',
  'https://www.amarujala.com/lucknow/cough-syrup-it-was-being-supplied-to-islamic-countries-drug-dealers-sold-a-bottle-worth-rs-140-for-rs-600-2025-12-04',
);
const _toi = FactSource(
  'Times of India, 26 Dec 2025: ₹40 a shot',
  'https://timesofindia.indiatimes.com/toi-plus/crime/40-a-shot-inside-indias-underground-cough-syrup-market/articleshow/126191721.cms',
);
const _cdsco = FactSource(
  'CDSCO: List of prohibited FDCs dated 02.06.2023',
  'https://cdsco.gov.in/opencms/resources/UploadCDSCOWeb/2018/UploadNewsFiles/List%20of%20Prohibited%20FDC%20drugs_%2014%20FDCs_%20dated%2002.06.2023.pdf',
);
const _hiraSingh = FactSource(
  'Supreme Court: Hira Singh v Union of India (2020)',
  'https://api.sci.gov.in/supremecourt/2014/6909/6909_2014_31_1505_21810_Judgement_22-Apr-2020.pdf',
);
const _allahabad = FactSource(
  'LiveLaw: Allahabad HC, codeine syrup for intoxication attracts NDPS (2026)',
  'https://www.livelaw.in/high-court/allahabad-high-court/allahabad-high-court-codeine-cough-syrup-permitted-limit-attracts-ndps-act-548809',
);
const _cbn = FactSource(
  'CBN: NDPS small and commercial quantity notification',
  'https://www.cbn.gov.in/pdf/qtynotif.pdf',
);
const _nyaaya = FactSource(
  'Nyaaya: Codeine under the NDPS Act',
  'https://nyaaya.org/legal-explainer/codeine/',
);
const _dor64a = FactSource(
  'Department of Revenue: Special provision for addicts (NDPS Section 64A)',
  'https://dor.gov.in/special-provision-addicts',
);
const _pib = FactSource(
  'PIB / NDDTC AIIMS: Magnitude of Substance Use in India (2019)',
  'https://www.pib.gov.in/newsite/PrintRelease.aspx?relid=188688',
);
const _tip45 = FactSource(
  'SAMHSA TIP 45: Detoxification and Substance Abuse Treatment, ch. 4',
  'https://www.ncbi.nlm.nih.gov/books/NBK310652/',
);
const _who2009 = FactSource(
  'WHO 2009: Guidelines for pharmacological treatment of opioid dependence',
  'https://www.ncbi.nlm.nih.gov/books/NBK143185/',
);

const _sprite = FactSource(
  'Coca-Cola US: Sprite Original nutrition facts (12 fl oz can)',
  'https://www.coca-cola.com/us/en/brands/sprite/products/original',
);
const _ahaSugar = FactSource(
  'American Heart Association: Added Sugars (reviewed 2024)',
  'https://www.heart.org/en/healthy-living/healthy-eating/eat-smart/sugar/added-sugars',
);
const _ratliff = FactSource(
  'Ratliff JC et al. Prescription H1 antihistamine use and obesity (NHANES). Obesity 2010',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC3221329/',
);
const _opiad = FactSource(
  'Palliative Care Network of Wisconsin, Fast Fact #284: Opioid-Induced Androgen Deficiency (2025)',
  'https://www.mypcnow.org/fast-fact/opioid-induced-androgen-deficiency/',
);
const _cappuccio = FactSource(
  'Cappuccio FP et al. Meta-analysis of short sleep duration and obesity. Sleep 2008',
  'https://pmc.ncbi.nlm.nih.gov/articles/PMC2398753/',
);
const _whoAsianBmi = FactSource(
  'WHO expert consultation. Appropriate body-mass index for Asian populations. Lancet 2004',
  'https://pubmed.ncbi.nlm.nih.gov/14726171/',
);
const _idfWaist = FactSource(
  'IDF consensus worldwide definition of the metabolic syndrome (2006)',
  'https://idf.org/media/uploads/2023/05/attachments-30.pdf',
);
const _whoActivity = FactSource(
  'WHO fact sheet: Physical activity',
  'https://www.who.int/news-room/fact-sheets/detail/physical-activity',
);
const _seaborne = FactSource(
  'Seaborne RA et al. Human skeletal muscle possesses an epigenetic memory of hypertrophy. Sci Rep 2018',
  'https://www.nature.com/articles/s41598-018-20287-3',
);

const realityFacts = <RealityFact>[
  // BODY, FAT & TEETH
  RealityFact(
    id: 'body_sugar_bottle',
    category: RealityCategory.body,
    text:
        'Indian cough syrups tested in 2024 were 53–70% sugar. A 100 ml bottle of that is 50 g or more of sugar you sip slowly, coating your teeth for hours.',
    template:
        'You have logged {totalMl}. If yours is a sugar syrup like the Indian ones tested in 2024 (53–70% sugar), that is at least {sugarG} of sugar and {kcal}.',
    sources: [_indiaSugar, _own],
  ),
  RealityFact(
    id: 'body_who_limit',
    category: RealityCategory.body,
    text:
        'WHO puts the ideal limit at about 25 g of free sugar a day. At 50% sugar, 50 ml of syrup hits it. A 100 ml bottle is double.',
    sources: [_who, _indiaSugar],
  ),
  RealityFact(
    id: 'body_fat_maths',
    category: RealityCategory.body,
    text:
        'About 7,700 extra kcal is roughly 1 kg of body fat. At 50% sugar, that is under 4 litres of syrup.',
    template:
        'Your logged syrup sugar alone is about {kcal}. By the 7,700 kcal per kg rule of thumb, that is roughly {fatKg} of body fat, before the sweets.',
    sources: [_hall, _own],
  ),
  RealityFact(
    id: 'body_sweet_pull',
    category: RealityCategory.body,
    text:
        'Opioids pull you toward sweets. People on long-term opioids eat more sugar and carry more weight than people who don\'t.',
    notifyText:
        'The habit pulls you toward sweets. Long-term users eat more sugar and carry more weight.',
    sources: [_sugarPull],
  ),
  RealityFact(
    id: 'body_weight_log',
    category: RealityCategory.body,
    text:
        'Log your weight here once a week. The numbers will say what the mirror doesn\'t.',
    template:
        'You weighed {weightFirst} on {weightFirstDate}. Now {weightNow}. That is {weightChange}.',
    notifyText: 'Step on the scale and log it. Numbers don\'t argue.',
    sources: [_own],
  ),
  // BODY: fit then, fat now (sources: docs/reality-check-research.md §1b).
  // In-app only: no notifyText, so none of these is ever a notification.
  RealityFact(
    id: 'body_soda_can',
    category: RealityCategory.body,
    text:
        'One 355 ml can of Sprite: 140 kcal and 38 g of sugar, by Coca-Cola\'s own label. The American Heart Association\'s limit for a man is about 9 teaspoons (150 kcal) of added sugar a day. One can of mixer nearly uses up the whole day.',
    sources: [_sprite, _ahaSugar],
  ),
  RealityFact(
    id: 'body_antihistamine',
    category: RealityCategory.body,
    text:
        'The other half of the bottle is an antihistamine (promethazine, or chlorpheniramine in Indian syrups). In a US survey, adults on prescription antihistamines weighed more, had bigger waists and had 55% higher odds of being overweight.',
    sources: [_ratliff, _phensedyl],
  ),
  RealityFact(
    id: 'body_low_t_fat',
    category: RealityCategory.body,
    text:
        'Opioids drag testosterone down. Doctors list what that does: weight gain, fatigue, less muscle and more body fat.',
    sources: [_opiad, _bawor],
  ),
  RealityFact(
    id: 'body_sleep_fat',
    category: RealityCategory.body,
    text:
        'Across 604,509 adults, short sleepers had 1.55 times the odds of obesity. Each hour of sleep lost went with about 0.35 more BMI points.',
    sources: [_cappuccio],
  ),
  RealityFact(
    id: 'body_asian_bmi',
    category: RealityCategory.body,
    text:
        'Asian bodies carry more fat at the same BMI. WHO marks 23 as increased risk and 27.5 as high risk for Asian people, not the usual 25 and 30.',
    sources: [_whoAsianBmi],
  ),
  RealityFact(
    id: 'body_waist_90',
    category: RealityCategory.body,
    text:
        'For South Asian men, a waist of 90 cm or more is central obesity by the International Diabetes Federation\'s definition. Measure yours.',
    sources: [_idfWaist],
  ),
  RealityFact(
    id: 'body_gain_maths',
    category: RealityCategory.body,
    text:
        'Every kilo you put on is roughly 7,700 kcal you ate and never burned. Set your fit weight and the app does the sum for you.',
    sources: [_hall],
  ),
  RealityFact(
    id: 'body_inactive',
    category: RealityCategory.body,
    text:
        'WHO\'s minimum for adults is 150 minutes of moderate activity a week. Nearly a third of adults miss it. Hours sedated on the sofa count for nothing.',
    sources: [_whoActivity],
  ),
  RealityFact(
    id: 'body_gut',
    category: RealityCategory.body,
    text:
        'Opioids slow your gut. Opioid-induced constipation shows up in 40–80% of people on opioids in many studies.',
    sources: [_constipation],
  ),
  RealityFact(
    id: 'body_teeth_rot',
    category: RealityCategory.body,
    text:
        'Syrup cuts your saliva and feeds mouth bacteria. Dentists have published cases of rampant decay in young cough-syrup addicts. Bad breath comes with it.',
    sources: [_caries, _hkCough],
  ),
  RealityFact(
    id: 'body_enamel_gone',
    category: RealityCategory.body,
    text:
        'Once a cavity forms, that enamel is gone for good. It does not grow back. A dentist can only drill and fill.',
    notifyText:
        'Once a cavity forms, that enamel is gone for good. It does not grow back.',
    sources: [_nidcr],
  ),
  RealityFact(
    id: 'body_alcohol_inside',
    category: RealityCategory.body,
    text:
        'The US promethazine-codeine label lists 7% alcohol in the syrup itself. "Cough medicine" can be a drink with an opioid in it.',
    sources: [_fdaPc],
  ),
  RealityFact(
    id: 'body_sleep_apnea',
    category: RealityCategory.body,
    text:
        'About 1 in 4 long-term opioid users has central sleep apnoea: during sleep, the brain stops sending the signal to breathe.',
    hard: true,
    sources: [_apnea],
  ),
  RealityFact(
    id: 'body_paracetamol',
    category: RealityCategory.body,
    text:
        'If any syrup or pill you stack contains paracetamol, the adult limit is 4 g in 24 hours. Going over it can damage your liver.',
    sources: [_nhsParacetamol],
  ),

  // SEX & HORMONES
  RealityFact(
    id: 'sex_testosterone',
    category: RealityCategory.sex,
    text:
        'Men on regular opioids average about 165 ng/dL less testosterone than men who aren\'t.',
    notifyText:
        'Regular use cuts testosterone in men by about 165 ng/dL on average.',
    hard: true,
    sources: [_bawor],
  ),
  RealityFact(
    id: 'sex_ed',
    category: RealityCategory.sex,
    text:
        'A third of men using illicit opioids in one clinic reported erectile dysfunction. Across studies of men aged 28–49 on average, it was 21–52%.',
    notifyText:
        'Up to half the men in studies of this habit report erection problems.',
    hard: true,
    sources: [_cioe],
  ),

  // BRAIN & MOOD
  RealityFact(
    id: 'brain_depression',
    category: RealityCategory.brain,
    text:
        'More than 180 days on opioids came with a 51% higher risk of new depression in a study of 49,770 people. The syrup is not fixing your mood. It is part of it.',
    notifyText:
        'More than 6 months of use came with 51% higher risk of new depression.',
    sources: [_scherrer],
  ),
  RealityFact(
    id: 'brain_memory',
    category: RealityCategory.brain,
    text:
        'Long-term opioid users score worse on working memory and mental flexibility: the part of you that holds a plan and changes it when it fails.',
    sources: [_baldacchino],
  ),
  RealityFact(
    id: 'brain_impulsive',
    category: RealityCategory.brain,
    text:
        'The same studies found more impulsive, riskier choices. The "just one more bottle" call is made by a brain that tests worse at exactly that.',
    sources: [_baldacchino],
  ),
  RealityFact(
    id: 'brain_driving',
    category: RealityCategory.brain,
    text:
        'The label says it can cause marked drowsiness and impair the abilities you need to drive a car or run machinery.',
    sources: [_fdaPc],
  ),
  RealityFact(
    id: 'brain_crash',
    category: RealityCategory.brain,
    text:
        'Prescription opioid use came with 2.29 times the odds of being in a crash. On a bike in Indian traffic, that is your body on the line.',
    sources: [_crash],
  ),
  RealityFact(
    id: 'brain_hook_speed',
    category: RealityCategory.brain,
    text:
        'In a North Indian clinic, 89% of cough-syrup dependents reached daily use within 6 months of starting. 54% got there in under a month.',
    sources: [_mattoo],
  ),
  RealityFact(
    id: 'brain_three_days',
    category: RealityCategory.brain,
    text:
        'UK law makes codeine packs say "Can cause addiction" and "For three days use only". You are far past three days.',
    template:
        'UK law makes codeine packs say "Can cause addiction" and "For three days use only". Your first logged use was {daysSinceFirstUse} days ago.',
    sources: [_mhra, _own],
  ),

  // DANGER
  RealityFact(
    id: 'danger_benzo_mix',
    category: RealityCategory.danger,
    text:
        'Opioid cough syrup plus benzos: the FDA boxed warning says the mix can cause profound sedation, slowed breathing, coma and death.',
    template:
        'You logged lean and benzos on the same day {benzoMixDays}. The FDA boxed warning for that mix: profound sedation, slowed breathing, coma and death.',
    hard: true,
    sources: [_fdaBox, _own],
  ),
  RealityFact(
    id: 'danger_benzo_odds',
    category: RealityCategory.danger,
    text:
        'Adding benzos to opioids came with 2.14 times the odds of an overdose ER visit or hospital admission.',
    hard: true,
    sources: [_sun],
  ),
  RealityFact(
    id: 'danger_benzo_deaths',
    category: RealityCategory.danger,
    text:
        'In 2021, nearly 14% of US opioid overdose deaths also involved benzodiazepines.',
    sources: [_nidaBenzo],
  ),
  RealityFact(
    id: 'danger_alcohol_mix',
    category: RealityCategory.danger,
    text:
        'Alcohol hits the same breathing centre. The FDA lists it with benzos as a downer that can turn an opioid dose fatal.',
    template:
        'You logged lean and alcohol on the same day {alcoholMixDays}. Alcohol hits the same breathing centre. The FDA lists that mix as one that can kill.',
    hard: true,
    sources: [_fdaBox, _own],
  ),
  RealityFact(
    id: 'danger_promethazine',
    category: RealityCategory.danger,
    text:
        'Promethazine slows the breathing centre on its own, on top of codeine. The FDA label calls the effect additive.',
    sources: [_fdaPc],
  ),
  RealityFact(
    id: 'danger_tolerance',
    category: RealityCategory.danger,
    text:
        'It can take as little as a week to lose tolerance. Going back to your old amount after a break is how people stop breathing.',
    template:
        'Your longest clean run is {longestStreak}. After as little as a week clean, your old amount is no longer what your body can take. That is how people stop breathing.',
    notifyText:
        'Tolerance can drop in about a week. Your old amount is not your amount anymore.',
    hard: true,
    sources: [_hhs, _own],
  ),
  RealityFact(
    id: 'danger_prison_129',
    category: RealityCategory.danger,
    text:
        'In the first 2 weeks after release from prison, overdose death risk was 129 times higher. Same trap: tolerance gone, old dose back.',
    hard: true,
    sources: [_binswanger],
  ),
  RealityFact(
    id: 'danger_ultra_rapid',
    category: RealityCategory.danger,
    text:
        'Some livers turn codeine into morphine fast and completely. FDA labels put it at 1–10% of people in some groups. You can\'t tell by feel which one you are.',
    sources: [_fdaCodeine],
  ),
  RealityFact(
    id: 'danger_death_rate',
    category: RealityCategory.danger,
    text:
        'People dependent on opioids die at about 14.7 times the rate of people their age.',
    hard: true,
    sources: [_degenhardt],
  ),
  RealityFact(
    id: 'danger_label_dose',
    category: RealityCategory.danger,
    text:
        'The label for a 10 mg per 5 ml codeine syrup allows at most 30 ml in a whole day, in 5 ml doses. A 100 ml bottle is more than 3 days of maximum dosing.',
    template:
        'Your average logged dose is {avgMl}. The label allows at most 30 ml in a whole day. One of your doses is {labelTimes} that daily maximum.',
    hard: true,
    sources: [_fdaPc, _own],
  ),
  RealityFact(
    id: 'danger_codeine_mg',
    category: RealityCategory.danger,
    text:
        'Common codeine syrups carry 10 mg of codeine in every 5 ml. A 100 ml bottle is 200 mg of codeine.',
    template:
        'You have logged {totalMl}. At 10 mg per 5 ml, that is {codeineMg} of codeine.',
    sources: [_phensedyl, _fdaPc, _own],
  ),
  RealityFact(
    id: 'danger_signs',
    category: RealityCategory.danger,
    text:
        'Can\'t be woken, slow or shallow breathing, gurgling, blue or grey lips: that is an overdose. Call your SOS contact and get to a hospital now.',
    sources: [_cdcOverdose],
  ),

  // MONEY
  RealityFact(
    id: 'money_total',
    category: RealityCategory.money,
    text:
        'Set your daily spend and log what each use costs. This screen will then show your exact rupees.',
    template:
        'You have put about {spentTotal} into this since you started logging.',
    notifyText: 'Open the app and look at the rupee total. It\'s yours.',
    hard: true,
    sources: [_own],
  ),
  RealityFact(
    id: 'money_year_pace',
    category: RealityCategory.money,
    text:
        'Your yearly cost shows up here once you log costs or set a daily spend.',
    template:
        'Your last 30 days cost about {spent30}. At that pace that is {spentYearPace} a year.',
    notifyText: 'At this pace, a year of it costs more than you think. Check.',
    hard: true,
    sources: [_own],
  ),
  RealityFact(
    id: 'money_kept',
    category: RealityCategory.money,
    text: 'Every clean day keeps your daily spend in your pocket.',
    template: 'Your clean days have kept about {savedTotal} in your pocket.',
    sources: [_own],
  ),
  RealityFact(
    id: 'money_markup',
    category: RealityCategory.money,
    text:
        'Bottles printed at ₹140–190 sell for ₹300–600 on the street. You pay a dealer double for the same bottle.',
    sources: [_hindu, _bhaskar, _amarUjala],
  ),
  RealityFact(
    id: 'money_shots',
    category: RealityCategory.money,
    text:
        'In eastern UP, one 100 ml bottle gets poured into ₹40–60 shots, and a single shop empties 20–25 bottles a night. Somebody is making a living off evenings like yours.',
    sources: [_toi],
  ),
  RealityFact(
    id: 'money_per_use',
    category: RealityCategory.money,
    text:
        'Log the real cost each time. The average becomes impossible to ignore.',
    template:
        'Your average logged cost per use is {avgCost}, across {costedUses}.',
    sources: [_own],
  ),

  // TIME
  RealityFact(
    id: 'time_sedated',
    category: RealityCategory.time,
    text:
        'The label doses it every 4–6 hours because that is how long each dose works on you. Every use rents out an evening.',
    template:
        '{leanUses} logged uses at 4 or more hours each is at least {hoursSedated} sedated. That is {daysSedated} of your life.',
    hard: true,
    sources: [_fdaPc, _own],
  ),
  RealityFact(
    id: 'time_window',
    category: RealityCategory.time,
    text:
        'Log every use with its real time. The app will show you exactly which hours own you.',
    template:
        '{windowPct} of your logged uses landed in your risk window ({windowLabel}). You already know when it happens.',
    notifyText: 'This is the window where it usually happens. You know that.',
    sources: [_own],
  ),
  RealityFact(
    id: 'time_late_night',
    category: RealityCategory.time,
    text: 'Late-night use plus sleep is when slowed breathing goes unnoticed.',
    template:
        '{lateNightUses} of your logged uses were between 11 pm and 4 am, the hours when slowed breathing goes unnoticed.',
    sources: [_own, _apnea],
  ),
  RealityFact(
    id: 'time_use_share',
    category: RealityCategory.time,
    text:
        'Count the days, not the doses. The share of days you use is the habit.',
    template:
        'You used on {useDays} of the {trackedDays} you have tracked. That is {usePct}.',
    notifyText: 'Count your use days this month. The share is the habit.',
    sources: [_own],
  ),

  // LAW (INDIA)
  RealityFact(
    id: 'law_fdc_ban',
    category: RealityCategory.law,
    text:
        'Since 2 June 2023, chlorpheniramine + codeine syrup, the Corex and Phensedyl formula, is on India\'s list of banned combinations for manufacture, sale and distribution.',
    sources: [_cdsco],
  ),
  RealityFact(
    id: 'law_whole_weight',
    category: RealityCategory.law,
    text:
        'Held for getting high, codeine syrup falls under NDPS, and courts count the whole syrup weight, not just the codeine. 1 kg is commercial quantity. Ten 100 ml bottles of thick syrup already weigh more than that.',
    sources: [_hiraSingh, _allahabad],
  ),
  RealityFact(
    id: 'law_punishment',
    category: RealityCategory.law,
    text:
        'Commercial quantity under NDPS Section 21: 10 to 20 years of rigorous imprisonment and a ₹1–2 lakh fine. Section 37 makes bail very hard.',
    hard: true,
    sources: [_nyaaya, _allahabad],
  ),
  RealityFact(
    id: 'law_small_quantity',
    category: RealityCategory.law,
    text:
        'The NDPS "small quantity" line for codeine is 10 g. Once the whole syrup weight counts, one 100 ml bottle is already past it.',
    sources: [_cbn, _allahabad],
  ),
  RealityFact(
    id: 'law_chemist',
    category: RealityCategory.law,
    text:
        'A chemist selling codeine syrup without a prescription is breaking the Drugs and Cosmetics Act. The one who sells to you knows it.',
    sources: [_allahabad, _bhaskar],
  ),
  RealityFact(
    id: 'law_64a',
    category: RealityCategory.law,
    text:
        'NDPS Section 64A: someone charged with use or a small quantity who volunteers for de-addiction treatment at a government-recognised centre and completes it can get immunity.',
    sources: [_dor64a],
  ),

  // PEOPLE & SCALE
  RealityFact(
    id: 'people_friends',
    category: RealityCategory.people,
    text:
        'In an Indian clinic, 89% of cough-syrup dependents were started by friends. They began at 23 on average and were in treatment by 27.',
    sources: [_mattoo],
  ),
  RealityFact(
    id: 'people_more_drugs',
    category: RealityCategory.people,
    text:
        'In the same clinic, 72% were also using other substances, and 92% had opioid withdrawal when they stopped.',
    sources: [_mattoo],
  ),
  RealityFact(
    id: 'people_scale',
    category: RealityCategory.people,
    text:
        'About 1 crore Indians use pharmaceutical opioids. Common is not the same as normal.',
    sources: [_pib],
  ),
  RealityFact(
    id: 'people_treatment_gap',
    category: RealityCategory.people,
    text:
        'Only about 1 in 20 Indians dependent on drugs has ever had inpatient treatment or hospital care for it.',
    sources: [_pib],
  ),

  // WHAT YOU GET BACK
  RealityFact(
    id: 'back_withdrawal_ends',
    category: RealityCategory.comeback,
    text:
        'Withdrawal from short-acting opioids starts 8–24 hours after the last dose and lasts about 4–10 days. That is the price. It ends.',
    notifyText: 'The worst of stopping lasts about 4 to 10 days. It ends.',
    sources: [_tip45],
  ),
  RealityFact(
    id: 'back_testosterone',
    category: RealityCategory.comeback,
    text:
        'In men cutting down opioids, testosterone rose significantly within the first month.',
    notifyText: 'Cut down and testosterone climbs back, often within a month.',
    sources: [_kallman],
  ),
  RealityFact(
    id: 'back_early_teeth',
    category: RealityCategory.comeback,
    text:
        'Early tooth decay can still be stopped. Before a hole forms, fluoride and saliva can repair enamel. After, it can\'t.',
    sources: [_nidcr],
  ),
  RealityFact(
    id: 'back_doctor_meds',
    category: RealityCategory.comeback,
    text:
        'Doctor-led treatment with buprenorphine or methadone is WHO-recommended for opioid dependence. A psychiatrist or de-addiction doctor can start it.',
    sources: [_who2009],
  ),
  RealityFact(
    id: 'back_muscle_memory',
    category: RealityCategory.comeback,
    text:
        'Muscle remembers. In a small 2018 study, men lifted for 7 weeks, stopped for 7 until the muscle was gone, then lifted again. The second round built the most. The fit version of you is not gone. It is waiting.',
    sources: [_seaborne],
  ),
  RealityFact(
    id: 'back_record',
    category: RealityCategory.comeback,
    text: 'Your longest clean run shows up here. Beat it.',
    template:
        'Your record is {longestStreak} clean. Right now: {streak}. The record is the only number here you set on purpose.',
    notifyText: 'Your clean record is waiting to be beaten. Tonight counts.',
    sources: [_own],
  ),
];

final Map<String, RealityFact> realityFactsById = {
  for (final fact in realityFacts) fact.id: fact,
};

/// A short after-save pool with immediate safety relevance.
final afterLogFacts = [
  for (final fact in realityFacts)
    if (const {
      'danger_benzo_mix',
      'danger_alcohol_mix',
      'danger_tolerance',
      'danger_signs',
    }.contains(fact.id))
      fact,
];
