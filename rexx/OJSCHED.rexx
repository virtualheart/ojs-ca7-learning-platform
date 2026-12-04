/* REXX */
/*********************************************************************/
/* */
/* MODULE   : OJSCHED */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* VERSION  : FINAL+CA7 (ADDS SCHEDULE CYCLES, PER-JOB JCL LOCATION */
/*            JES-ID / LAST-RUN TRACKING FOR THE MONITOR SCREEN) */
/* */
/* FUNCTION : Main scheduler driver. */
/*            - Reads OPENJES.CONTROL job definitions, now includin */
/*              DSN=/MEMBER= (which JCL library/member to submit) */
/*              and CYCLE=/DAYS=/DOM=/MONTHS=/DATES= (schedule type */
/*              CA-7 style: DAILY/WEEKLY/MONTHLY/QUARTERLY/ */
/*              SEMIANNUAL/YEARLY/CUSTOM) */
/*            - Reads OPENJES.STATE  (persisted job status, JES job */
/*              ID, and last-run date/time - the data the monitor */
/*              screen displays) */
/*            - For each job: checks HELD/CANCELLED flag, schedule */
/*              eligibility, time match, running state, retry count */
/*            - Delegates SUBMIT / MONITOR / CYCLE / LOG work to */
/*              external REXX function modules (small & independent, */
/*              per project coding rules) */
/*            - Rewrites OPENJES.STATE at end of each cycle */
/* */
/* NOTE ON CONTINUOUS OPERATION */
/*   MVS 3.8J / TSO REXX has no native "sleep". This module loops */
/*   with a coarse elapsed-time spin using TIME('E') when MAXCYCLE= */
/*   Normal batch use keeps MAXCYCLE=1 and relies on external */
/*   re-drive (see OJSCHED.jcl). See prior release notes - unchange */
/* */
/*********************************************************************/

  ADDRESS TSO

  CTLDD    = 'CTLIN'
  STATEDD  = 'STATEIO'
  CYCLESEC = 60
  MAXCYCLE = 1

  CYCLENO = 0
  DO WHILE CYCLENO < MAXCYCLE | MAXCYCLE = 0
    CYCLENO = CYCLENO + 1
    CALL RUNCYCLE
    IF CYCLENO < MAXCYCLE | MAXCYCLE = 0 THEN
      CALL SPINWAIT CYCLESEC
  END

  EXIT 0

/*================================================================= */
/* RUNCYCLE - ONE FULL PASS OVER THE CONTROL TABLE */
/*================================================================= */
RUNCYCLE:

  "EXECIO * DISKR" CTLDD "(STEM CTL. FINIS"
  IF RC > 0 THEN DO
    CALL OJSLOG '*SYSTEM', 'ERROR', , ,
        'CANNOT READ CONTROL TABLE RC='RC
    RETURN
  END

  JOBCNT = 0
  CURR   = 0
  DO IX = 1 TO CTL.0
    LINE = STRIP(CTL.IX)
    IF LINE = '' THEN ITERATE
    IF LEFT(LINE,1) = '*' THEN ITERATE
    EQPOS = POS('=',LINE)
    IF EQPOS = 0 THEN ITERATE
    KEY = TRANSLATE(STRIP(SUBSTR(LINE,1,EQPOS-1)))
    VAL = STRIP(SUBSTR(LINE,EQPOS+1))
    SELECT
      WHEN KEY = 'JOB' THEN DO
        JOBCNT = JOBCNT + 1
        CURR = JOBCNT
        JOB.CURR.NAME     = TRANSLATE(VAL)
        JOB.CURR.DSN      = ''
        JOB.CURR.MEMBER   = ''
        JOB.CURR.TIME     = ''
        JOB.CURR.NEXT     = ''
        JOB.CURR.COND     = '0000'
        JOB.CURR.WAITFOR  = ''
        JOB.CURR.WAITFORDS = ''
        JOB.CURR.WAITFORANY = ''
        JOB.CURR.DUEOUT   = ''
        JOB.CURR.CYCLE    = ''
        JOB.CURR.DAYS     = ''
        JOB.CURR.FREQ     = ''
        JOB.CURR.DOM      = ''
        JOB.CURR.MONTHS   = ''
        JOB.CURR.DATES    = ''
        JOB.CURR.MAXRETRY = 0
        JOB.CURR.STATUS   = 'ACTIVE'
        JOB.CURR.HOLDDATE = ''
      END
      WHEN KEY = 'DSN'      & CURR>0 THEN JOB.CURR.DSN      = VAL
      WHEN KEY='MEMBER' &CURR>0 THEN JOB.CURR.MEMBER =TRANSLATE(VAL)
      WHEN KEY = 'TIME'     & CURR>0 THEN JOB.CURR.TIME     = VAL
      WHEN KEY='NEXT'   &CURR>0 THEN JOB.CURR.NEXT   =TRANSLATE(VAL)
      WHEN KEY = 'COND'     & CURR>0 THEN JOB.CURR.COND     = VAL
      WHEN KEY='WAITFOR'&CURR>0 THEN JOB.CURR.WAITFOR=TRANSLATE(VAL)
      WHEN KEY = 'WAITFORDS'& CURR>0 THEN JOB.CURR.WAITFORDS = VAL
      WHEN KEY = 'WAITFORANY' & CURR>0 THEN
        JOB.CURR.WAITFORANY = TRANSLATE(VAL)
      WHEN KEY = 'DUEOUT'   & CURR>0 THEN JOB.CURR.DUEOUT   = VAL
      WHEN KEY='CYCLE'  &CURR>0 THEN JOB.CURR.CYCLE  =TRANSLATE(VAL)
      WHEN KEY='DAYS'   &CURR>0 THEN JOB.CURR.DAYS   =TRANSLATE(VAL)
      WHEN KEY='FREQ'   &CURR>0 THEN JOB.CURR.FREQ   =TRANSLATE(VAL)
      WHEN KEY='DOM'    &CURR>0 THEN JOB.CURR.DOM    =TRANSLATE(VAL)
      WHEN KEY='MONTHS' &CURR>0 THEN JOB.CURR.MONTHS =TRANSLATE(VAL)
      WHEN KEY = 'DATES'    & CURR>0 THEN JOB.CURR.DATES    = VAL
      WHEN KEY = 'MAXRETRY' & CURR>0 THEN JOB.CURR.MAXRETRY = VAL
      WHEN KEY='STATUS' &CURR>0 THEN JOB.CURR.STATUS =TRANSLATE(VAL)
      WHEN KEY = 'HOLDDATE' & CURR>0 THEN JOB.CURR.HOLDDATE = VAL
      OTHERWISE NOP
    END
  END

  IF JOBCNT = 0 THEN DO
    CALL OJSLOG '*SYSTEM', 'ERROR', , ,
        'CONTROL TABLE EMPTY OR UNREADABLE'
    RETURN
  END

  /*-- normalize legacy FREQ=/DAYS=-without-CYCLE= onto CYCLE= --*/
  DO IX = 1 TO JOBCNT
    IF JOB.IX.CYCLE = '' THEN DO
      IF JOB.IX.FREQ = 'DAILY' THEN JOB.IX.CYCLE = 'DAILY'
      ELSE IF JOB.IX.FREQ = 'MONTHEND' THEN DO
        JOB.IX.CYCLE = 'MONTHLY'
        JOB.IX.DOM   = 'LAST'
      END
      ELSE IF JOB.IX.DAYS <> '' THEN JOB.IX.CYCLE = 'WEEKLY'
    END
    IF JOB.IX.DSN    = '' THEN JOB.IX.DSN    = 'USER.JCL'
    IF JOB.IX.MEMBER = '' THEN JOB.IX.MEMBER = JOB.IX.NAME
  END

  /*-- auto-release any HELD job whose HOLDDATE= has arrived --*/
  DO IX = 1 TO JOBCNT
    IF JOB.IX.STATUS = 'HELD' & JOB.IX.HOLDDATE <> '' THEN DO
      IF DATE('S') >= JOB.IX.HOLDDATE THEN DO
        CALL OJSHOLDR JOB.IX.NAME, 'ACTIVE'
        JOB.IX.STATUS = 'ACTIVE'
        CALL OJSLOG JOB.IX.NAME, 'EXPIRE', , ,
            'HOLD EXPIRED - AUTO-RELEASED'
      END
    END
  END

  /*-- load persisted state --*/
  "EXECIO * DISKR" STATEDD "(STEM STL. FINIS"
  DO IX = 1 TO JOBCNT
    NM = JOB.IX.NAME
    ST.NM.STATUS    = 'PENDING'
    ST.NM.RETRIES   = 0
    ST.NM.LASTRC    = ''
    ST.NM.JESID     = ''
    ST.NM.LASTRDATE = ''
    ST.NM.LASTRTIME = ''
    ST.NM.REQCNT    = 0
    ST.NM.LASTTYPE  = ''
  END
  IF STL.0 > 0 THEN DO IX = 1 TO STL.0
    SL = STRIP(STL.IX)
    IF SL = '' THEN ITERATE
    PARSE VAR SL S_NAME S_STATUS S_RETRIES S_LASTRC S_JESID S_LRDATE,
                 S_LRTIME S_REQCNT S_LTYPE
    IF S_RETRIES = '' THEN S_RETRIES = 0
    IF S_REQCNT  = '' THEN S_REQCNT  = 0
    ST.S_NAME.STATUS    = S_STATUS
    ST.S_NAME.RETRIES   = S_RETRIES
    ST.S_NAME.LASTRC    = S_LASTRC
    ST.S_NAME.JESID     = S_JESID
    ST.S_NAME.LASTRDATE = S_LRDATE
    ST.S_NAME.LASTRTIME = S_LRTIME
    ST.S_NAME.REQCNT    = S_REQCNT + 0
    ST.S_NAME.LASTTYPE  = S_LTYPE
  END

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  TODAYDT  = DATE('S')

  /*-- daily rollover: a job that finished (COMPLETE or FAILED) on */
  /*-- PRIOR day is reset back to PENDING so it can run again today */
  /*-- Without this, a DAILY (or WEEKLY/MONTHLY/etc.) job would onl */
  /*-- ever fire once, ever - COMPLETE is a terminal state nothing */
  /*-- else clears automatically. This applies uniformly to every */
  /*-- trigger type (time/cycle, job-dependency, or dataset - see */
  /*-- WAITFORDS= below): CYCLE/TIME eligibility (or dataset */
  /*-- existence, or the predecessor's OWN state) still gates WHEN */
  /*-- reset-to-PENDING job actually fires, so resetting eagerly he */
  /*-- cannot cause anything to run before it's really due - a WEEK */
  /*-- job just sits PENDING (shown as REQ by the monitor screen, */
  /*-- since its CYCLE doesn't match today) until its actual day co */
  /*-- around again. Schedule-level HELD/CANCELLED status (separate */
  /*-- from this run-state) is untouched here. */
  DO IX = 1 TO JOBCNT
    NM = JOB.IX.NAME
    IF (ST.NM.STATUS = 'COMPLETE' | ST.NM.STATUS = 'FAILED'),
       & ST.NM.LASTRDATE <> '' & ST.NM.LASTRDATE <> TODAYDT THEN DO
      ST.NM.STATUS  = 'PENDING'
      ST.NM.RETRIES = 0
      ST.NM.REQCNT  = 0
      CALL OJSLOG NM, 'ROLLOVER', , ,
          'NEW DAY - ELIGIBLE FOR A FRESH RUN'
    END
  END

  /*-- pass 1: progress jobs already RUNNING --*/
  DO IX = 1 TO JOBCNT
    NM = JOB.IX.NAME
    IF ST.NM.STATUS = 'RUNNING' THEN DO
      MNAME = JOB.IX.MEMBER
      IF MNAME = '' THEN MNAME = NM
      MSTATE = OJSMON(MNAME)
      SELECT
        WHEN MSTATE = 'RUNNING' THEN NOP
        WHEN MSTATE = 'WAITING' THEN NOP
        WHEN LEFT(MSTATE,4) = 'DONE' THEN DO
          PARSE VAR MSTATE 'DONE' RCVAL
          ST.NM.LASTRC = STRIP(RCVAL)
          IF DATATYPE(STRIP(RCVAL),'N') = 0 THEN DO
            ST.NM.STATUS = 'FAILED'
            CALL OJSLOG NM, 'COMPLETE', , STRIP(RCVAL),,
                 'RC UNAVAILABLE - JOB LOG NOT READ'
          END
          ELSE IF STRIP(RCVAL) <= JOB.IX.COND THEN DO
            IF ST.NM.REQCNT > 0 THEN DO
              ST.NM.REQCNT = ST.NM.REQCNT - 1
              CALL OJSLOG NM, 'COMPLETE', , STRIP(RCVAL),
                          'RERUN - REMAINING' ST.NM.REQCNT
              IF ST.NM.REQCNT > 0 THEN
                CALL DOSUBMIT NM, JOB.IX.DSN, JOB.IX.MEMBER
              ELSE DO
                ST.NM.STATUS = 'COMPLETE'
                CALL OJSLOG NM, 'COMPLETE', , ,
                    'RERUN SEQUENCE COMPLETE'
                CALL FIRECHILDREN NM
              END
            END
            ELSE DO
              ST.NM.STATUS = 'COMPLETE'
              CALL OJSLOG NM, 'COMPLETE', , STRIP(RCVAL), ''
              CALL FIRECHILDREN NM
            END
          END
          ELSE DO
            CALL OJSLOG NM, 'FAIL', , STRIP(RCVAL), ''
            CALL HANDLEFAIL IX NM
          END
        END
        WHEN MSTATE = 'ABEND' THEN DO
          CALL OJSLOG NM, 'ABEND', , , ''
          CALL HANDLEFAIL IX NM
        END
        WHEN MSTATE = 'PURGED' THEN DO
          /* JES no longer knows the job (output purged).  Clear the */
          /* stale RUNNING state instead of lying forever.           */
          ST.NM.STATUS  = 'FAILED'
          ST.NM.LASTRC  = '????'
          CALL OJSLOG NM, 'PURGED', , '????',,
               'JOB NOT IN JES - STATE CLEARED'
        END
        OTHERWISE
          CALL OJSLOG NM, 'UNKNOWN', , , '('MSTATE')'
      END
    END
  END

  /*-- pass 2: submit newly-eligible time/cycle- and/or dataset- */
  /*-- triggered jobs. Pure job-dependency-only jobs (WAITFOR=/ */
  /*-- WAITFORANY= with no TIME= and no WAITFORDS=) are NOT checked */
  /*-- here - they only fire via FIRECHILDREN when a predecessor */
  /*-- completes, exactly as before. A job may combine any of TIME= */
  /*-- WAITFORDS=, WAITFOR= (AND - every named job must complete), */
  /*-- WAITFORANY= (OR - any one named job completing is enough) - */
  /*-- specified conditions must hold simultaneously. */
  DO IX = 1 TO JOBCNT
    NM = JOB.IX.NAME

    IF JOB.IX.STATUS = 'HELD'      THEN ITERATE
    IF JOB.IX.STATUS = 'CANCELLED' THEN ITERATE
    IF ST.NM.STATUS = 'RUNNING'    THEN ITERATE
    IF ST.NM.STATUS = 'COMPLETE'   THEN ITERATE
    IF JOB.IX.TIME = '' & JOB.IX.WAITFORDS = '' THEN ITERATE

    IF JOB.IX.TIME <> '' THEN DO
      IF JOB.IX.TIME <> NOWHHMM THEN ITERATE
      ELIGIBLE = OJSCYC(JOB.IX.CYCLE, JOB.IX.DAYS, JOB.IX.DOM,,
                         JOB.IX.MONTHS, JOB.IX.DATES)
      IF ELIGIBLE = 0 THEN ITERATE
    END

    IF JOB.IX.WAITFORDS <> '' THEN DO
      IF ALLDSNOK(JOB.IX.WAITFORDS) = 0 THEN ITERATE
    END

    IF JOB.IX.WAITFOR <> '' THEN DO
      IF ALLREQDONE(JOB.IX.WAITFOR) = 0 THEN ITERATE
    END

    IF JOB.IX.WAITFORANY <> '' THEN DO
      IF ANYREQDONE(JOB.IX.WAITFORANY) = 0 THEN ITERATE
    END

    CALL DOSUBMIT NM, JOB.IX.DSN, JOB.IX.MEMBER
  END

  /*-- write state back out --*/
  STL.0 = 0
  DO IX = 1 TO JOBCNT
    NM = JOB.IX.NAME
    STL.0 = STL.0 + 1
    OJSIDX = STL.0
    STL.OJSIDX = NM ST.NM.STATUS ST.NM.RETRIES ST.NM.LASTRC,
                   ST.NM.JESID ST.NM.LASTRDATE ST.NM.LASTRTIME,
                   ST.NM.REQCNT ST.NM.LASTTYPE
  END
  "EXECIO" STL.0 "DISKW" STATEDD "(STEM STL. FINIS"

RETURN

/*================================================================= */
/* DOSUBMIT - SUBMIT ONE JOB, RECORD JOBID/RUN TIME, MARK RUNNING */
/*   Every call to DOSUBMIT from within OJSCHED (pass 2, FIRECHILDR */
/*   or a retry in HANDLEFAIL) is, by definition, an automatic acti */
/*   operator-driven submissions (demand/rerun/rerun-from-top/force */
/*   go through their own separate modules, which set LASTTYPE=DEMA */
/*   themselves - see OJSDEMND/OJSRERUN/OJSRRTOP/OJSFORCE. */
/*================================================================= */
DOSUBMIT:
  PARSE ARG DNAME, DDSN, DMEMBER
  SUBRESULT = OJSSUB(DNAME, DDSN, DMEMBER)
  PARSE VAR SUBRESULT SUBRC DJESID
  IF DJESID = '' THEN DJESID = '-'
  IF SUBRC = 0 THEN DO
    ST.DNAME.STATUS    = 'RUNNING'
    ST.DNAME.JESID     = DJESID
    ST.DNAME.LASTRDATE = DATE('S')
    ST.DNAME.LASTRTIME = NOWHHMM
    ST.DNAME.LASTTYPE  = 'AUTO'
    CALL OJSLOG DNAME, 'SUBMIT', DJESID, , ''
  END
  ELSE
    CALL OJSLOG DNAME, 'SUBFAIL', , SUBRC, ''
RETURN

/*================================================================= */
/* FIRECHILDREN - FIND JOBS WAITING ON A JUST-COMPLETED PREDECESSOR */
/*   WAITFOR= (AND - every named job must complete) and WAITFORANY= */
/*   (OR - any one named job completing is enough) may both name mo */
/*   than one job, comma-separated, and a child may combine both at */
/*   once. A completing PARENT is a candidate trigger for any child */
/*   naming it in EITHER list; the child only actually fires once */
/*   whichever of the two conditions are specified are BOTH satisfi */
/*================================================================= */
FIRECHILDREN:
  PARSE ARG PARENT
  DO JX = 1 TO JOBCNT
    ISCAND = (WORDPOS(PARENT, TRANSLATE(JOB.JX.WAITFOR,' ',',')) > 0),
           | (WORDPOS(PARENT, TRANSLATE(JOB.JX.WAITFORANY,' ',
               ',')) > 0)
    IF ISCAND THEN DO
      CHILD = JOB.JX.NAME
      IF ST.CHILD.STATUS = 'PENDING' THEN DO
        OK = 1
        IF JOB.JX.WAITFOR <> '' THEN DO
          IF ALLREQDONE(JOB.JX.WAITFOR) = 0 THEN OK = 0
        END
        IF JOB.JX.WAITFORANY <> '' THEN DO
          IF ANYREQDONE(JOB.JX.WAITFORANY) = 0 THEN OK = 0
        END
        IF OK THEN
          CALL DOSUBMIT CHILD, JOB.JX.DSN, JOB.JX.MEMBER
      END
    END
  END
RETURN

/*================================================================= */
/* ALLREQDONE - TRUE IF EVERY COMMA-SEPARATED JOB NAME IN WLIST HAS */
/*              STATUS=COMPLETE IN THE IN-MEMORY STATE TABLE */
/*================================================================= */
ALLREQDONE: PROCEDURE EXPOSE ST.
  ARG WLIST
  WLIST = TRANSLATE(WLIST,' ',',')
  DO WI = 1 TO WORDS(WLIST)
    WNAME = WORD(WLIST,WI)
    IF ST.WNAME.STATUS <> 'COMPLETE' THEN RETURN 0
  END
RETURN 1

/*================================================================= */
/* ANYREQDONE - TRUE IF AT LEAST ONE COMMA-SEPARATED JOB NAME IN WL */
/*              HAS STATUS=COMPLETE IN THE IN-MEMORY STATE TABLE - */
/*              THE OR-CONDITION COUNTERPART TO ALLREQDONE'S AND. */
/*================================================================= */
ANYREQDONE: PROCEDURE EXPOSE ST.
  ARG WLIST
  WLIST = TRANSLATE(WLIST,' ',',')
  DO WI = 1 TO WORDS(WLIST)
    WNAME = WORD(WLIST,WI)
    IF ST.WNAME.STATUS = 'COMPLETE' THEN RETURN 1
  END
RETURN 0

/*================================================================= */
/* ALLDSNOK - TRUE IF EVERY COMMA-SEPARATED DATASET NAME IN DLIST */
/*            EXISTS IN THE CATALOG (SYSDSN() = 'OK'). USED FOR */
/*            WAITFORDS= dataset-triggered eligibility. */
/*            NOTE: uses bare (unquoted) dataset names, matching th */
/*            project's own ALLOC-command convention throughout - i */
/*            your installation's TSO profile enforces a dataset-na */
/*            PREFIX, either account for that in your control table */
/*            WAITFORDS= entries or adjust this call to wrap DSN in */
/*            literal quotes (see doc/README.md's dataset-trigger */
/*            section for the same PREFIX consideration already not */
/*            for installation in doc/INSTALL.md). */
/*================================================================= */
ALLDSNOK: PROCEDURE
  ARG DLIST
  DLIST = TRANSLATE(DLIST,' ',',')
  DO DI = 1 TO WORDS(DLIST)
    DSN = WORD(DLIST,DI)
    IF SYSDSN(DSN) <> 'OK' THEN RETURN 0
  END
RETURN 1

/*================================================================= */
/* HANDLEFAIL - RETRY LOGIC ON JOB FAILURE / ABEND */
/*================================================================= */
HANDLEFAIL:
  PARSE ARG FIX, FNAME
  RETRIES = ST.FNAME.RETRIES + 0
  MAXR    = JOB.FIX.MAXRETRY + 0
  IF RETRIES < MAXR THEN DO
    ST.FNAME.RETRIES = RETRIES + 1
    CALL OJSLOG FNAME, 'RETRY', , , (RETRIES+1) 'OF' MAXR
    CALL DOSUBMIT FNAME, JOB.FIX.DSN, JOB.FIX.MEMBER
  END
  ELSE DO
    ST.FNAME.STATUS = 'FAILED'
    CALL OJSLOG FNAME, 'EXHAUST', , , 'MANUAL ACTION REQUIRED'
  END
RETURN

/*================================================================= */
/* SPINWAIT - COARSE ELAPSED-TIME DELAY (NO NATIVE TSO SLEEP) */
/*================================================================= */
SPINWAIT:
  PARSE ARG SECS
  T0 = TIME('E')
  DO WHILE TIME('E') - T0 < SECS
    NOP
  END
RETURN

