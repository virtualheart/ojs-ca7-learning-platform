/* REXX */
/*********************************************************************/
/* MODULE   : OJSHOLDR */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Set a job's STATUS= field in OPENJES.CONTROL to */
/*            ACTIVE, HELD, or CANCELLED - the CA-7 "hold"/"release */
/*            "cancel" actions against the job's *next scheduled */
/*            run* (a job already executing is unaffected). */
/* */
/*            HELD supports an optional HOLDDATE= (YYYYMMDD): the */
/*            job auto-releases itself the first scheduler cycle on */
/*            or after that date (checked in OJSCHED). Omit it for */
/*            CA-7-style indefinite hold that only a manual RELEASE */
/*            clears. Any existing HOLDDATE= is removed whenever th */
/*            new status is not HELD, or when HELD is set with no */
/*            date (so a later plain "H" clears a stale date). */
/* */
/*            External function - called as: */
/*              OJSHOLDR(jobname, newstatus [,holddate]) */
/* */
/* RETURNS  : 1 = job found and updated, 0 = job not found */
/*********************************************************************/

  ARG HJNAME, HNEWSTAT, HHOLDDT
  HJNAME   = TRANSLATE(STRIP(HJNAME))
  HNEWSTAT = TRANSLATE(STRIP(HNEWSTAT))
  HHOLDDT  = STRIP(HHOLDDT)

  ADDRESS TSO "ALLOC F(HOLDDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR HOLDDD (STEM HC. FINIS"

  FOUNDSTAT = 0
  FOUNDJOB  = 0
  INBLOCK   = 0

  /*-- pass 1: update STATUS= in place, drop any old HOLDDATE= line */
  NEWCT = 0
  DO HX = 1 TO HC.0
    HLINE = STRIP(HC.HX)
    IF HLINE = '' | LEFT(HLINE,1) = '*' THEN DO
      NEWCT = NEWCT + 1; NEWHC.NEWCT = HC.HX
      ITERATE
    END
    EQP = POS('=',HLINE)
    IF EQP = 0 THEN DO
      NEWCT = NEWCT + 1; NEWHC.NEWCT = HC.HX
      ITERATE
    END
    HKEY = TRANSLATE(STRIP(SUBSTR(HLINE,1,EQP-1)))
    HVAL = STRIP(SUBSTR(HLINE,EQP+1))

    IF HKEY = 'JOB' THEN DO
      INBLOCK = (TRANSLATE(HVAL) = HJNAME)
      IF INBLOCK THEN FOUNDJOB = 1
      NEWCT = NEWCT + 1; NEWHC.NEWCT = HC.HX
      ITERATE
    END

    IF INBLOCK & HKEY = 'STATUS' THEN DO
      NEWCT = NEWCT + 1; NEWHC.NEWCT = 'STATUS='HNEWSTAT
      FOUNDSTAT = 1
      IF HNEWSTAT = 'HELD' & HHOLDDT <> '' THEN DO
        NEWCT = NEWCT + 1; NEWHC.NEWCT = 'HOLDDATE='HHOLDDT
      END
      ITERATE
    END

    /* drop - rewritten above */
    IF INBLOCK & HKEY = 'HOLDDATE' THEN ITERATE

    NEWCT = NEWCT + 1; NEWHC.NEWCT = HC.HX
  END

  IF FOUNDJOB & (FOUNDSTAT = 0) THEN
    CALL INSERTSTATUS
  ELSE DO
    HC.0 = NEWCT
    DO HX = 1 TO NEWCT
      HC.HX = NEWHC.HX
    END
  END

  ADDRESS TSO "EXECIO" HC.0 "DISKW HOLDDD (STEM HC. FINIS"
  ADDRESS TSO "FREE F(HOLDDD)"

  IF FOUNDJOB THEN DO
    SELECT
      WHEN HNEWSTAT = 'HELD' THEN HEVENT = 'HOLD'
      WHEN HNEWSTAT = 'ACTIVE' THEN HEVENT = 'RELEASE'
      WHEN HNEWSTAT = 'CANCELLED' THEN HEVENT = 'CANCEL'
      OTHERWISE HEVENT = 'STATUS'
    END
    HDETAIL = ''
    IF HEVENT = 'HOLD' & HHOLDDT <> '' THEN HDETAIL = 'UNTIL' HHOLDDT
    ELSE IF HEVENT = 'HOLD' THEN HDETAIL = 'INDEFINITE'
    CALL OJSLOG HJNAME, HEVENT, , , HDETAIL
  END

RETURN FOUNDJOB

/*================================================================= */
/* INSERTSTATUS - JOB HAD NO STATUS= LINE; ADD ONE (+ HOLDDATE) AFT */
/*                ITS JOB= LINE, USING THE PASS-1 OUTPUT AS INPUT */
/*================================================================= */
INSERTSTATUS:
  FINALCT = 0
  DO HX = 1 TO NEWCT
    FINALCT = FINALCT + 1
    FINALHC.FINALCT = NEWHC.HX
    HLINE = STRIP(NEWHC.HX)
    EQP = POS('=',HLINE)
    IF EQP > 0 THEN DO
      HKEY = TRANSLATE(STRIP(SUBSTR(HLINE,1,EQP-1)))
      HVAL = STRIP(SUBSTR(HLINE,EQP+1))
      IF HKEY = 'JOB' & TRANSLATE(HVAL) = HJNAME THEN DO
        FINALCT = FINALCT + 1
        FINALHC.FINALCT = 'STATUS='HNEWSTAT
        IF HNEWSTAT = 'HELD' & HHOLDDT <> '' THEN DO
          FINALCT = FINALCT + 1
          FINALHC.FINALCT = 'HOLDDATE='HHOLDDT
        END
      END
    END
  END
  HC.0 = FINALCT
  DO HX = 1 TO FINALCT
    HC.HX = FINALHC.HX
  END
RETURN

