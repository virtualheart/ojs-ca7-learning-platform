/* REXX */
/*********************************************************************/
/* MODULE   : OJSCAL */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Calendar helper used by the scheduler to support */
/*            DAYS= and FREQ= control-table entries. */
/*            External function - called as OJSCAL('DOW') or         */
/*            OJSCAL('MONTHEND') for TODAY, or OJSCAL('DOW', */
/*            '20260815') for an ARBITRARY date (YYYYMMDD) - added */
/*            so OJSFRCX (Forecast) can ask "would this match on a */
/*            FUTURE date" without a second, duplicated calendar */
/*            implementation. Every existing single-argument call */
/*            site is unaffected - ASOF defaults to today exactly */
/*            like before when omitted. */
/* RETURNS  : DOW request      -> MON/TUE/WED/THU/FRI/SAT/SUN */
/*            MONTHEND request -> 1 if ASOF is the last calendar */
/*                                 day of its month, else 0 */
/*********************************************************************/

  ARG REQUEST, ASOF
  REQUEST = TRANSLATE(STRIP(REQUEST))
  ASOF = STRIP(ASOF)
  /* YYYYMMDD, defaults to today */
  IF ASOF = '' THEN ASOF = DATE('S')

  SELECT
    WHEN REQUEST = 'DOW' THEN DO
      DAYNAMES = 'MON TUE WED THU FRI SAT SUN'
      /* DATE('W') returns weekday name in some RTEs; guard both     */
      WNAME = TRANSLATE(DATE('W', ASOF, 'S'))
      IF LENGTH(WNAME) >= 3 THEN
        RETURN LEFT(WNAME,3)
      /* fallback: derive from Julian/base date arithmetic           */
      /* days since 1/1/0001 (approx)*/
      BASEDAYS = DATE('B', ASOF, 'S')
      DIDX = (BASEDAYS // 7) + 1
      RETURN WORD(DAYNAMES,DIDX)
    END

    WHEN REQUEST = 'MONTHEND' THEN DO
      MM      = SUBSTR(ASOF,5,2)
      TOMORROW_BASE = DATE('B',ASOF,'S') + 1
      TOMORROW = DATE('S',TOMORROW_BASE,'B')
      TMM = SUBSTR(TOMORROW,5,2)
      IF TMM <> MM THEN RETURN 1
      ELSE RETURN 0
    END

    WHEN REQUEST = 'DOM' THEN
      RETURN STRIP(SUBSTR(ASOF,7,2),'L','0')

    WHEN REQUEST = 'MON3' THEN
      /* JAN..DEC    */
      RETURN TRANSLATE(LEFT(DATE('M', ASOF, 'S'),3))

    OTHERWISE
      RETURN ''
  END

