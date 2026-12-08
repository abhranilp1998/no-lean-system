# Self taper (lean / codeine syrup): research note

Compiled 8 Dec 2026 IST for NO LEAN's offline "Self taper" section. General information, not medical advice. The app is offline, so everything below is embedded as static text in `lib/features/taper/domain/taper_guide.dart`. Per the owner's rules the app adds **no helpline or emergency numbers**; warning signs point to the user's own SOS contact, a doctor or the nearest hospital. The existing lock-screen "Call 112" is unchanged.

Detailed withdrawal timeline and OTC symptom relief were researched earlier for the Withdrawal guide (see that guide's sources); this note covers what the taper adds.

## 1. How fast to cut (rules adopted in the app)
| Source | What it says |
|---|---|
| HHS Guide for Clinicians on Appropriate Dosage Reduction or Discontinuation of Long-Term Opioid Analgesics (2019) | Don't taper rapidly or stop suddenly. "Common tapers involve dose reduction of 5% to 20% every 4 weeks." "Slower tapers (e.g., 10% per month or slower) are often better tolerated ..., especially following opioid use for more than a year." Faster option: "a decrease of 10% of the original dose per week or slower (until 30% of the original dose is reached, followed by a weekly decrease of 10% of the remaining dose)". Tapers "might have to be paused and restarted". "It takes as little as a week to lose tolerance and ... there is a risk of overdose if they return to their original dose." |
| CDC Clinical Practice Guideline for Prescribing Opioids for Pain (MMWR 2022, Rec. 5) | After ≥1 year of use, "tapers of 10% per month or slower are likely to be better tolerated". Significant withdrawal "can signal the need to further slow the taper rate". Tapers "might have to be paused ... and might have to be slowed as patients reach low dosages". Before reversing a taper, weigh risks carefully. Warn of overdose "on abrupt return to a previously prescribed higher dose because of loss of opioid tolerance". |
| NICE NG215 (2022) 1.5.10–1.5.11 | Slow, stepwise reduction "proportionate to the existing dose, so that decrements become smaller as the dose is lowered"; schedule can be modified to let intolerable symptoms settle before the next cut; give the person control over the pace. |

**Adopted in the app (never faster than this):**
- Cuts are 10% of the starting dose per step until 30% of it is left, then 10% of the current dose per step (HHS). Every target is rounded to something you can measure: 5 ml steps (a teaspoon) at 20 ml and above, 2.5 ml below. Each step drops by at least one measure. The last step is 2.5 ml every other day, then stop (HHS: when the smallest dose is reached, stretch the gap between doses).
- Three paces:
  - **Slow**: 4-week steps (10% per month). Recommended when he has used for more than a year (CDC/HHS).
  - **Gentle** (default): 2-week steps (about 20% per 4 weeks, the top of HHS's "5–20% every 4 weeks").
  - **Standard**: 1-week steps (HHS's "10% of the original dose per week or slower"). Nothing faster exists in the app.
- The plan never moves down by itself. When a step's days are up, he taps "I'm ready for the next step". If his last check-ins show strong symptoms, the app suggests **Hold** (adds 7 days to the current step) instead. Hold is always available. The app never speeds up.
- Going over target: no punishment. He can re-plan from what he really takes now. Re-planning is only ever user-chosen; the plan never goes back up automatically, and a re-plan can't start above his original starting dose.

## 2. Mixing and promethazine
- FDA boxed warning (2016, opioid analgesics **and opioid cough products**): opioids with benzodiazepines or other CNS depressants (alcohol, sleeping pills, other opioids, gabapentin/pregabalin) can cause "profound sedation, respiratory depression, coma, and death".
- Promethazine/codeine label (FDA, DailyMed): "Promethazine exerts a depressant effect on the respiratory center that is independent of and additive to that of other respiratory depressants, including codeine." Avoid with benzodiazepines, other CNS depressants or alcohol. Indian syrups often carry chlorpheniramine or promethazine; stopping long-term high-dose sedating antihistamines can add rebound poor sleep, restlessness, nausea and sweating (see the Withdrawal guide research).
- App text: don't mix with benzos, alcohol, sleeping pills or other syrups; taper only the syrup he already takes; one source, one measured dose.

## 3. Benzos are not in the self taper
- BNF / NICE CKS: "Withdrawal of a benzodiazepine should be gradual because abrupt withdrawal may produce confusion, toxic psychosis, convulsions, or a condition resembling delirium tremens."
- NICE NG215 patient decision aid: stopping suddenly or too fast can cause withdrawal that is "very serious, and even life-threatening"; tapering usually takes many weeks to a year, often by switching to diazepam, with a healthcare professional.
- App text: benzo tapering must be doctor-led. Don't stop benzos suddenly on your own; seizures can happen. Benzo logs never reset the lean timer (unchanged rule).

## 4. When to hold, when to get help
- Hold the step (stay at the current dose longer) when withdrawal is strong: can't sleep, sweating, cramps, diarrhoea, strong cravings, very anxious (CDC: significant withdrawal → slow the taper; NICE: let symptoms settle before the next cut).
- Go to a hospital / call your SOS contact now: very slow or shallow breathing, can't wake him up or lips turning blue, a seizure, chest pain or a racing heart that doesn't settle, confusion, vomiting or diarrhoea so bad he can't keep water down for a day (dehydration: little dark urine, dizziness, fainting), blood in vomit or stool, thoughts of hurting himself (CDC 2022; MedlinePlus; StatPearls Opioid Withdrawal; FDA label).
- See a doctor: if the taper keeps failing, if he's also on benzos, has heart/lung/liver problems, epilepsy, or is pregnant. Doctor-led options (buprenorphine, methadone, lofexidine, clonidine) make withdrawal easier (NICE CG52; WHO 2009). In India, government de-addiction centres (NDDTC AIIMS network) and psychiatrists can supervise; the app names no numbers.

## 5. Loss of tolerance
After even about a week at a lower dose, the body handles less. Going back to the old amount, especially after a break or with benzos/alcohol, can stop breathing (HHS 2019; CDC 2022; MedlinePlus). Shown on every taper screen.

## Sources
- HHS Guide for Clinicians on the Appropriate Dosage Reduction or Discontinuation of Long-Term Opioid Analgesics (Oct 2019) — https://www.hhs.gov/system/files/Dosage_Reduction_Discontinuation.pdf (CDC mirror: https://www.cdc.gov/overdose-prevention/media/pdfs/2024/03/Guide-for-Clinicians-on-the-Appropriate-Dosage-Reduction-Opioid-Analgesics.pdf)
- Dowell D et al. Patient-Centered Reduction or Discontinuation of Long-term Opioid Analgesics: The HHS Guide for Clinicians. JAMA 2019 — https://pmc.ncbi.nlm.nih.gov/articles/PMC7145754/
- CDC Clinical Practice Guideline for Prescribing Opioids for Pain — United States, 2022 (MMWR Recomm Rep 71(3)) — https://www.cdc.gov/mmwr/volumes/71/rr/rr7103a1.htm
- NICE NG215 Medicines associated with dependence or withdrawal symptoms (2022) — https://www.nice.org.uk/guidance/ng215/chapter/Recommendations · patient decision aid — https://www.nice.org.uk/guidance/ng215/resources/patient-decision-aid-pdf-13072600334
- NICE CKS Benzodiazepine and z-drug withdrawal — https://cks.nice.org.uk/topics/benzodiazepine-z-drug-withdrawal/management/benzodiazepine-z-drug-withdrawal/
- BNF Hypnotics and anxiolytics — https://bnf.nice.org.uk/treatment-summaries/hypnotics-and-anxiolytics/
- NICE CG52 Drug misuse in over 16s: opioid detoxification — https://www.nice.org.uk/guidance/cg52
- WHO 2009 Guidelines for psychosocially assisted pharmacological treatment of opioid dependence — https://www.ncbi.nlm.nih.gov/books/NBK143185/
- FDA 2016 safety announcement: opioid analgesics, opioid cough products and benzodiazepines — https://www.fda.gov/drugs/food-and-drug-administration-overdose-prevention-framework/new-safety-measures-announced-opioid-analgesics-prescription-opioid-cough-products-and
- FDA label, Promethazine HCl and Codeine Phosphate Oral Solution — https://www.accessdata.fda.gov/drugsatfda_docs/label/2025/008306Orig1s036lbl.pdf · DailyMed — https://dailymed.nlm.nih.gov/dailymed/fda/fdaDrugXsl.cfm?setid=fd268952-e5c0-75ba-e053-6294a90a7410&type=display
- MedlinePlus: Opiate and opioid withdrawal — https://medlineplus.gov/ency/article/000949.htm
- StatPearls: Opioid Withdrawal — https://www.ncbi.nlm.nih.gov/books/NBK526012/
- Mattoo SK et al. Abuse of codeine-containing cough syrups: a report from India. Addiction 1997 — https://pubmed.ncbi.nlm.nih.gov/9581010/
- Ambekar A et al. Magnitude of Substance Use in India 2019 (NDDTC AIIMS for MoSJE) — https://socialjustice.gov.in/writereaddata/UploadFile/Survey%20Report.pdf
