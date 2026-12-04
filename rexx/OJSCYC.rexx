/* REXX */
/*********************************************************************/
/* MODULE   : OJSCYC */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Cycle-type eligibility check, modeled after the */
/*            schedule types on enterprise schedulers such as CA-7: */
/*            DAILY, WEEKLY, MONTHLY, QUARTERLY, SEMIANNUAL, YEARLY */
/*            CUSTOM. */
/* */
/*            External function - called as:                         */
/*              OJSCYC(cycle, days, dom, months, dates) */
/*            for TODAY, or with a sixth argument, an explicit */
/*            YYYYMMDD date, to ask "would this match on that DATE" */
/*            instead - added so OJSFRCX (Forecast) can look ahead */
/*            without a second, duplicated cycle-matching */
/*            implementation. Every existing five-argument call sit */
/*            is unaffected - ASOF defaults to today exactly like */
/*            before when omitted. */
/* */
/*            cycle  : DAILY/WEEKLY/MONTHLY/QUARTERLY/SEMIANNUAL/ */
/*                     YEARLY/CUSTOM/'' (blank = no restriction) */
/*            days   : comma list, MON,TUE,...  (WEEKLY) */
/*            dom    : day-of-month number, or LAST for month-end */
/*                     (MONTHLY/QUARTERLY/SEMIANNUAL/YEARLY) */
/*            months : comma list of 3-letter month abbreviations */
/*                     (QUARTERLY/SEMIANNUAL/YEARLY) */
/*            dates  : comma list of explicit YYYYMMDD dates */
/*                     (CUSTOM) */
/*            asof   : OPTIONAL - YYYYMMDD date to evaluate instead */
/*                     of today. Defaults to today when omitted. */
/* */
/* RETURNS  : 1 = job is due on ASOF (today if omitted), 0 = not du */
/*********************************************************************/

  ARG CYCLE, DAYS, DOM, MONTHS, DATES, ASOF

  CYCLE = TRANSLATE(STRIP(CYCLE))
  ASOF = STRIP(ASOF)
  /* YYYYMMDD, defaults to today */
  IF ASOF = '' THEN ASOF = DATE('S')

  IF CYCLE = '' THEN RETURN 1          /* no schedule filter defined */

  SELECT

    WHEN CYCLE = 'DAILY' THEN
      RETURN 1

    WHEN CYCLE = 'WEEKLY' THEN DO
      ASOFDOW = OJSCAL('DOW', ASOF)
      IF WORDPOS(ASOFDOW, TRANSLATE(DAYS,' ',',')) > 0 THEN RETURN 1
      RETURN 0
    END

    WHEN CYCLE = 'MONTHLY' THEN
      RETURN DOMMATCH(DOM, ASOF)

    WHEN CYCLE='QUARTERLY'|CYCLE='SEMIANNUAL'|CYCLE='YEARLY' THEN DO
      ASOFMON = OJSCAL('MON3', ASOF)
      IF WORDPOS(ASOFMON, TRANSLATE(MONTHS,' ',',')) = 0 THEN RETURN 0
      RETURN DOMMATCH(DOM, ASOF)
    END

    WHEN CYCLE = 'CUSTOM' THEN DO
      IF WORDPOS(ASOF, TRANSLATE(DATES,' ',',')) > 0 THEN RETURN 1
      RETURN 0
    END

    OTHERWISE
      RETURN 1                          /* unrecognized cycle -      */
                                         /* fail open so a typo doe */
                                         /* not silently skip a job */
  END

/*================================================================= */
/* DOMMATCH - COMPARE A CONTROL-TABLE DOM= VALUE TO ASOF */
/*================================================================= */
DOMMATCH: PROCEDURE
  ARG WANTDOM, ASOF
  WANTDOM = TRANSLATE(STRIP(WANTDOM))
  IF WANTDOM = 'LAST' THEN RETURN OJSCAL('MONTHEND', ASOF)
  IF WANTDOM = '' THEN RETURN 0
  IF WANTDOM = OJSCAL('DOM', ASOF) THEN RETURN 1
RETURN 0

