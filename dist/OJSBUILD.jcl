//OJSBUILD JOB (OJS),'OJS SOURCE BUILD',CLASS=A,MSGCLASS=A,
//             NOTIFY=&SYSUID
//*--------------------------------------------------------------*
//* OPENJES SCHEDULER - MAINFRAME BATCH JOB AUTOMATION            *
//* SUBSYSTEM - SELF-UNLOADING DISTRIBUTION DECK                  *
//* REBUILDS OJS.EXEC, USER.JCL, OPENJES.CONTROL, OJS.PANELS,     *
//* OJS.MSGS, AND OJS.LEARN (THE CA-7 LEARNING PLATFORM LESSON    *
//* LIBRARY) FROM INLINE SOURCE. THE FIRST STEP DELETES THE       *
//* TARGETS, SO THIS JOB MAY BE RERUN ANY TIME AFTER OJSINST.jcl  *
//* HAS BEEN RUN ONCE.                                            *
//*--------------------------------------------------------------*
//*--------------------------------------------------------------*
//* DELETE EXISTING TARGETS SO THIS JOB CAN BE RERUN CLEANLY      *
//*--------------------------------------------------------------*
//DELDS    EXEC PGM=IEFBR14
//D1        DD DSN=OJS.EXEC,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D2        DD DSN=USER.JCL,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D3        DD DSN=OPENJES.CONTROL,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D4        DD DSN=OJS.PANELS,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D5        DD DSN=OJS.MSGS,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D6        DD DSN=OJS.LEARN,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//STEP1 EXEC PGM=IEBUPDTE,PARM=NEW
//SYSPRINT DD SYSOUT=*
//SYSUT2   DD DSN=OJS.EXEC,DISP=(NEW,CATLG,DELETE),
//            SPACE=(TRK,(10,10,10)),
//            DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//            UNIT=SYSDA
//SYSIN    DD DATA,DLM=@@
./ ADD NAME=OJSCHED,LIST=ALL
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
./ ADD NAME=OJSSUB,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSSUB */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Submit one JCL member and capture the JES-assigned jo */
/*            ID from the SUBMIT confirmation message - CA-7 style */
/*            queue tracking needs this to correlate a scheduled jo */
/*            with its actual JES2 job number. */
/* */
/*            External function - called as:                         */
/*              OJSSUB(jobname, dsn, member) */
/*            dsn/member default to USER.JCL and jobname if omitted */
/*            preserving compatibility with earlier control tables. */
/* */
/* RETURNS  : "rc jesid"  - e.g. "0 JOB12345" */
/*            rc is the TSO SUBMIT return code; jesid is '' if the */
/*            SUBMIT confirmation message could not be parsed. */
/*********************************************************************/

  ARG SJNAME, SDSN, SMEMBER

  IF SDSN    = '' THEN SDSN    = 'USER.JCL'
  IF SMEMBER = '' THEN SMEMBER = SJNAME

  MEMBER = "'"SDSN"("SMEMBER")'"

  X = OUTTRAP('SUBLINES.')
  ADDRESS TSO "SUBMIT" MEMBER
  SUBRC = RC
  X = OUTTRAP('OFF')

  JESID = ''
  IF SUBLINES.0 > 0 THEN DO SX = 1 TO SUBLINES.0
    SL = SUBLINES.SX
    IF POS('SUBMITTED',TRANSLATE(SL)) > 0 & POS('(',SL) > 0 THEN DO
      PARSE VAR SL . '(' JESID ')' .
      LEAVE
    END
  END

RETURN SUBRC JESID
./ ADD NAME=OJSMON,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSMON */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Determine the JES2 state of a previously submitted jo */
/*            and, once it has produced output, extract its          */
/*            condition code or ABEND code. */
/* */
/*            External function - called as OJSMON(jobname).         */
/* */
/* METHOD   : 1. TSO STATUS jobname  -> coarse queue position */
/*            2. If output is available, TSO OUTPUT jobname */
/*               PRINT(ddname) routes the job log to a work dataset */
/*               which is scanned for IEF142I / IEF450I style */
/*               condition-code and abend messages. */
/*            This mirrors how operators checked job results before */
/*            SDSF became universal, and needs no ISPF/SDSF service */
/* */
/* RETURNS  : 'WAITING'    - queued, not yet running */
/*            'RUNNING'    - executing */
/*            'DONE nnnn'  - completed, condition code nnnn */
/*            'ABEND'      - completed abnormally */
/*            'UNKNOWN'    - could not be determined this cycle */
/*********************************************************************/

  ARG MJNAME

  X = OUTTRAP('STLINES.')
  ADDRESS TSO "STATUS" MJNAME
  STATRC = RC
  X = OUTTRAP('OFF')

  STATTEXT = ''
  DO SX = 1 TO STLINES.0
    STATTEXT = STATTEXT STLINES.SX
  END
  STATTEXT = TRANSLATE(STATTEXT)

  IF POS('NOT FOUND',STATTEXT) > 0 THEN RETURN 'PURGED'
  IF POS('INPUT QUEUE',STATTEXT)  > 0 THEN RETURN 'WAITING'
  IF POS('READER QUEUE',STATTEXT) > 0 THEN RETURN 'WAITING'
  IF POS('EXECUTING',STATTEXT)    > 0 THEN RETURN 'RUNNING'
  IF POS('ACTIVE',STATTEXT)       > 0 THEN RETURN 'RUNNING'

  IF POS('OUTPUT QUEUE',STATTEXT) = 0 THEN RETURN 'UNKNOWN'

  /*-- job has finished executing - pull the job log and inspect it */

  /* MONOUT must already be allocated by the caller (OJSCHED.jcl  */
  /* has a //MONOUT DD).  If it is not, the job has finished but   */
  /* the log cannot be read - report DONE with an unknown RC.      */
  X = LISTDSI('MONOUT FILE')
  IF X <> 0 THEN RETURN 'DONE ----'

  X = OUTTRAP('OFF')
  ADDRESS TSO "OUTPUT" MJNAME "PRINT(MONOUT) DELETE"
  OUTRC = RC

  "EXECIO * DISKR MONOUT (STEM OJ. FINIS"

  IF OUTRC > 0 | OJ.0 = 0 THEN RETURN 'DONE ----'

  RESULT = 'UNKNOWN'
  DO OX = 1 TO OJ.0
    OLINE = TRANSLATE(OJ.OX)
    IF POS('ABEND',OLINE) > 0 THEN DO
      RESULT = 'ABEND'
      LEAVE
    END
    IF POS('COND CODE',OLINE) > 0 THEN DO
      CCPOS = POS('COND CODE',OLINE) + 10
      CCVAL = STRIP(SUBSTR(OLINE,CCPOS,4))
      IF DATATYPE(CCVAL,'N') THEN DO
        RESULT = 'DONE' RIGHT(CCVAL,4,'0')
      END
    END
  END

RETURN RESULT
./ ADD NAME=OJSLOG,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSLOG */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Dual-purpose logger. */
/*            1. OPENJES.LOG     - flat, human-readable audit trail */
/*               unchanged in spirit from every prior release. */
/*            2. OPENJES.HISTORY - structured run-history record, */
/*               one line per event, browsable via the new CA-7 */
/*               LRLOG-style screen (OJSLRLX/OJSLRLP) instead of */
/*               having to read free text. */
/* */
/*            External function/subroutine - called as: */
/*              CALL OJSLOG jobname, event, jesid, rc, detail */
/*            (comma-separated - this is a signature change from th */
/*            prior single-blob-of-text calling convention). jesid/ */
/*            may be blank (stored as '-'); detail is free text and */
/*            may itself contain spaces since it is always the last */
/*            field written. */
/* */
/*            EVENT is a short code, e.g.: SUBMIT, COMPLETE, FAIL, */
/*            ABEND, RETRY, EXHAUST, DEMAND, HOLD, RELEASE, CANCEL, */
/*            RERUN, RRTOP, FORCE, EXPIRE, ERROR. Not enforced as a */
/*            strict enumeration - free text works, but the LRLOG */
/*            screen's event filter matches on whatever you pass */
/*            here, so keeping it short and consistent is worth doi */
/*********************************************************************/

  PARSE ARG LJOB, LEVENT, LJESID, LRC, LDETAIL

  LJOB    = STRIP(LJOB);    IF LJOB    = '' THEN LJOB    = '*SYSTEM'
  LEVENT  = STRIP(LEVENT);  IF LEVENT  = '' THEN LEVENT  = 'INFO'
  LJESID  = STRIP(LJESID);  IF LJESID  = '' THEN LJESID  = '-'
  LRC     = STRIP(LRC);     IF LRC     = '' THEN LRC     = '-'
  LDETAIL = STRIP(LDETAIL)

  NOWTIME = TIME('N')
  NOWHHMM = SUBSTR(NOWTIME,1,2) || SUBSTR(NOWTIME,4,2)
  TODAY   = DATE('S')

  /*-- flat, human-readable line (OPENJES.LOG) --*/
  FLATLINE = NOWHHMM LJOB LEVENT
  IF LJESID  <> '-' THEN FLATLINE = FLATLINE LJESID
  IF LRC     <> '-' THEN FLATLINE = FLATLINE 'RC='LRC
  IF LDETAIL <> ''  THEN FLATLINE = FLATLINE LDETAIL

  FLATLINE = LEFT(FLATLINE,80)
  IF SYSDSN('OPENJES.LOG') <> 'OK' THEN
    ADDRESS TSO "ALLOC F(LOGDD) DSN(OPENJES.LOG) NEW CATALOG",
      "SPACE(10,10) TRACKS LRECL(80) RECFM(F B) DSORG(PS)"
  ELSE
    ADDRESS TSO "ALLOC F(LOGDD) DSN(OPENJES.LOG) MOD REUSE"
  LOG.1 = FLATLINE
  ADDRESS TSO "EXECIO 1 DISKW LOGDD (STEM LOG. FINIS"
  ADDRESS TSO "FREE F(LOGDD)"

  /*-- structured line (OPENJES.HISTORY) --*/
  HISTLINE = TODAY NOWHHMM LJOB LEVENT LJESID LRC
  IF LDETAIL <> '' THEN HISTLINE = HISTLINE LDETAIL

  HISTLINE = LEFT(HISTLINE,80)
  IF SYSDSN('OPENJES.HISTORY') <> 'OK' THEN
    ADDRESS TSO "ALLOC F(HISDD) DSN(OPENJES.HISTORY) NEW CATALOG",
      "SPACE(10,10) TRACKS LRECL(80) RECFM(F B) DSORG(PS)"
  ELSE
    ADDRESS TSO "ALLOC F(HISDD) DSN(OPENJES.HISTORY) MOD REUSE"
  HIS.1 = HISTLINE
  ADDRESS TSO "EXECIO 1 DISKW HISDD (STEM HIS. FINIS"
  ADDRESS TSO "FREE F(HISDD)"

RETURN 0
./ ADD NAME=OJSLIB,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSLIB */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Reset and allocate the OJS/ISPF libraries in the */
/*            CURRENT TSO session, so OJS starts without a */
/*            "library not allocated" / member-not-found error. */
/* */
/*            Run at the TSO READY prompt, BEFORE ISPF: */
/*              EX 'OJS.EXEC(OJSLIB)' */
/*            (or just type  OJSLIB  when SYSEXEC is set). */
/* */
/*            Do not run this from ISPF option 6 while ISPF is */
/*            active - it frees ISPPLIB/ISPMLIB underneath ISPF. */
/*********************************************************************/
ADDRESS TSO

FREEIT:
  "FREE F(SYSEXEC)"
  "FREE F(ISPPLIB)"
  "FREE F(ISPMLIB)"
  "FREE F(ISPSLIB)"
  "FREE F(ISPTLIB)"

  "ALLOC FI(SYSEXEC) DA('OJS.EXEC' 'ISP.SISPEXEC',",
        "'EUV.SEUVEXEC' 'SYS1.SBPXEXEC' 'CSQ520.SCSQEXEC',",
        "'IOE.SIOEEXEC' 'ASU.SASUEXEC') SHR REUSE"
  "ALLOC FI(ISPPLIB) DA('OJS.PANELS' 'USER.ISPPLIB',",
        "'ISP.SISPPENU') SHR REUSE"
  "ALLOC FI(ISPMLIB) DA('OJS.MSGS' 'ISP.SISPMENU') SHR REUSE"
  "ALLOC FI(ISPSLIB) DA('ISP.SISPSENU') SHR REUSE"
  "ALLOC FI(ISPTLIB) DA('ISP.SISPTENU') SHR REUSE"

  SAY 'OJSLIB: OJS/ISPF LIBRARIES ALLOCATED'
  SAY 'OJSLIB: SYSEXEC=OJS.EXEC ISPPLIB=OJS.PANELS USER.ISPPLIB'
  SAY 'OJSLIB: NOW TYPE  ISPF  AND USE OPTION O OR M'
EXIT 0
./ ADD NAME=OJSCAL,LIST=ALL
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
./ ADD NAME=OJSCYC,LIST=ALL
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
./ ADD NAME=OJSHOLDR,LIST=ALL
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
./ ADD NAME=OJSDEMND,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSDEMND */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "DEMAND" equivalent - submit a job right now, */
/*            bypassing its TIME=/CYCLE= schedule entirely, and */
/*            update OPENJES.STATE so the monitor screen reflects */
/*            the demand immediately (JES ID, run date/time). */
/* */
/*            External function - called as:                         */
/*              OJSDEMND(jobname) */
/* */
/* RETURNS  : "rc jesid"  (same convention as OJSSUB) */
/*            rc = 8 if the job name was not found in the control */
/*            table at all. */
/*********************************************************************/

  ARG DJNAME
  DJNAME = TRANSLATE(STRIP(DJNAME))

  /*-- look up DSN/MEMBER for this job in the control table --*/
  ADDRESS TSO "ALLOC F(DEMDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR DEMDD (STEM DC. FINIS"
  ADDRESS TSO "FREE F(DEMDD)"

  DDSN = ''
  DMEM = ''
  INBLOCK = 0
  DO DX = 1 TO DC.0
    DLINE = STRIP(DC.DX)
    IF DLINE = '' | LEFT(DLINE,1) = '*' THEN ITERATE
    EQP = POS('=',DLINE)
    IF EQP = 0 THEN ITERATE
    DKEY = TRANSLATE(STRIP(SUBSTR(DLINE,1,EQP-1)))
    DVAL = STRIP(SUBSTR(DLINE,EQP+1))
    IF DKEY = 'JOB' THEN
      INBLOCK = (TRANSLATE(DVAL) = DJNAME)
    ELSE IF INBLOCK THEN DO
      IF DKEY = 'DSN'    THEN DDSN = DVAL
      IF DKEY = 'MEMBER' THEN DMEM = TRANSLATE(DVAL)
    END
  END

  IF INBLOCK = 0 & DDSN = '' & DMEM = '' THEN DO
    FOUNDJOB = 0
    DO DX = 1 TO DC.0
      DLINE = STRIP(DC.DX)
      EQP = POS('=',DLINE)
      IF EQP = 0 THEN ITERATE
      DKEY = TRANSLATE(STRIP(SUBSTR(DLINE,1,EQP-1)))
      DVAL = STRIP(SUBSTR(DLINE,EQP+1))
      IF DKEY = 'JOB' & TRANSLATE(DVAL) = DJNAME THEN FOUNDJOB = 1
    END
    IF FOUNDJOB = 0 THEN RETURN '8 '
  END

  IF DDSN = '' THEN DDSN = 'USER.JCL'
  IF DMEM = '' THEN DMEM = DJNAME

  SUBRESULT = OJSSUB(DJNAME, DDSN, DMEM)
  PARSE VAR SUBRESULT SUBRC JESID
  IF JESID = '' THEN JESID = '-'

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)

  IF SUBRC = 0 THEN DO
    CALL UPDATESTATE
    CALL OJSLOG DJNAME, 'DEMAND', JESID, , ''
  END
  ELSE
    CALL OJSLOG DJNAME, 'DEMANDFAIL', , SUBRC, ''

RETURN SUBRC JESID

/*================================================================= */
/* UPDATESTATE - REFLECT THE DEMAND IN OPENJES.STATE */
/*================================================================= */
UPDATESTATE:
  ADDRESS TSO "ALLOC F(DSTDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR DSTDD (STEM DS. FINIS"

  HIT = 0
  DO SX = 1 TO DS.0
    PARSE VAR DS.SX S_NAME S_STATUS S_RETRIES S_LASTRC S_JESID,
                    S_LRDATE S_LRTIME S_REQCNT S_LTYPE
    IF TRANSLATE(S_NAME) = DJNAME THEN DO
      IF S_REQCNT = '' THEN S_REQCNT = 0
      DS.SX = DJNAME 'RUNNING 0' SUBRC JESID DATE('S') NOWHHMM,
              S_REQCNT 'DEMAND'
      HIT = 1
      LEAVE
    END
  END
  IF HIT = 0 THEN DO
    DS.0 = DS.0 + 1
    OJSIDX = DS.0
    DS.OJSIDX = DJNAME 'RUNNING 0' SUBRC JESID DATE('S') NOWHHMM,
              '0 DEMAND'
  END

  ADDRESS TSO "EXECIO" DS.0 "DISKW DSTDD (STEM DS. FINIS"
  ADDRESS TSO "FREE F(DSTDD)"
RETURN
./ ADD NAME=OJSPANEL,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSPANEL */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Top-level ISPF menu dispatcher, modeled after CA-7's */
/*            main function-select screen. Invoke from a TSO/ISPF    */
/*            option or from an ISPF SELECT service.                 */
/*********************************************************************/

  ADDRESS ISPEXEC
  "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  OPT = ' '
  /* Full four-digit date; &ZDATE is only 7 display columns in the */
  /* panel text field, which truncated the last digit.             */
  OJSDAY = DATE('S')
  OJSDAY = SUBSTR(OJSDAY,1,4)'/'SUBSTR(OJSDAY,5,2)'/'SUBSTR(OJSDAY,7,2)
  DO FOREVER
    "DISPLAY PANEL(OJSMENU)"
    IF RC > 4 THEN LEAVE                 /* PF3/END from the menu    */

    SELECT
      WHEN OPT = '1' THEN "SELECT CMD(%OJSJOBED)"
      WHEN OPT = '2' THEN "SELECT CMD(%OJSMONX)"
      WHEN OPT = '3' THEN CALL DOHOLDREL
      WHEN OPT = '4' THEN CALL DODEMAND
      WHEN OPT = '5' THEN "SELECT CMD(%OJSLRLX)"
      WHEN OPT = '6' THEN "SELECT CMD(%OJSFLOWX)"
      WHEN OPT = '7' THEN "SELECT CMD(%OJSDOCX)"
      WHEN OPT = '8' THEN "SELECT CMD(%OJSFRCX)"
      WHEN TRANSLATE(OPT) = 'X' THEN LEAVE
      OTHERWISE NOP
    END
  END

  "LIBDEF ISPPLIB"

EXIT 0

/*================================================================= */
/* DOHOLDREL - PROMPT FOR JOBNAME + ACTION [+ HOLD-UNTIL DATE] */
/*================================================================= */
DOHOLDREL:
  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
  HMSG = ' '
  DO FOREVER
    "DISPLAY PANEL(OJSHOLDP)"
    IF RC <> 0 THEN LEAVE
    HJOB  = TRANSLATE(STRIP(HJOB))
    HACT  = TRANSLATE(STRIP(HACT))
    HDATE = STRIP(HDATE)
    IF HJOB = '' & HACT = '' THEN LEAVE
    IF HJOB = '' THEN DO
      HMSG = 'ENTER A JOB NAME'
      ITERATE
    END
    IF HACT <> 'ACTIVE' & HACT <> 'HELD' & HACT <> 'CANCELLED' THEN DO
      HMSG = 'ACTION MUST BE ACTIVE, HELD, OR CANCELLED'
      ITERATE
    END
    RESULT = OJSHOLDR(HJOB, HACT, HDATE)
    IF RESULT = 1 THEN DO
      HMSG = HJOB 'SET TO' HACT
      IF HACT = 'HELD' & HDATE <> '' THEN
        HMSG = HJOB 'HELD UNTIL' HDATE
      HJOB = ''; HACT = ''; HDATE = ''
      "DISPLAY PANEL(OJSHOLDP)"
      LEAVE
    END
    HMSG = 'JOB NOT FOUND IN OPENJES.CONTROL'
  END
  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
RETURN

/*================================================================= */
/* DODEMAND - PROMPT FOR JOBNAME, CALL OJSDEMND */
/*================================================================= */
DODEMAND:
  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
  HMSG = ' '
  DO FOREVER
    "DISPLAY PANEL(OJSDEMNP)"
    IF RC <> 0 THEN LEAVE
    DJOB = TRANSLATE(STRIP(DJOB))
    IF DJOB = '' THEN DO
      HMSG = 'ENTER A JOB NAME'
      ITERATE
    END
    RESULT = OJSDEMND(DJOB)
    PARSE VAR RESULT DRC DJESID
    IF DRC = 0 THEN DO
      HMSG = DJOB 'DEMANDED -' DJESID
      DJOB = ''
      "DISPLAY PANEL(OJSDEMNP)"
      LEAVE
    END
    HMSG = 'DEMAND FAILED - SEE OPENJES.LOG'
  END
  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
RETURN
./ ADD NAME=OJSJOBED,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSJOBED */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job definition maintenance - CA-7 "job definition */
/*            screen" equivalent. Loads OPENJES.CONTROL into an ISP */
/*            table, shows a one-line job list via OJSJOBP, and  */
/*            edits one job on OJSJOBE. PF7/PF8 are handled by    */
/*            TBDISPL; supports ADD (OJSADDP prompt) and DEL, and  */
/*            rewrites OPENJES.CONTROL on exit (PF3).                */
/*            exit (PF3). */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSJTBL'

  /* ISPF creates table variables at their current REXX length, so */
  /* pre-size every field before TBCREATE; otherwise long data set  */
  /* names and 9/10-character job names are truncated to 8 bytes.   */
  JOBNAME  = COPIES(' ',11)
  DSN      = COPIES(' ',44)
  MEMBER   = COPIES(' ',9)
  JTIME    = COPIES(' ',7)
  COND     = COPIES(' ',6)
  MAXRTRY  = COPIES(' ',9)
  CYCLE    = COPIES(' ',10)
  DAYS     = COPIES(' ',28)
  DOM      = COPIES(' ',8)
  MONTHS   = COPIES(' ',12)
  DATES    = COPIES(' ',20)
  WAITFOR  = COPIES(' ',26)
  WFDS     = COPIES(' ',24)
  WFANY    = COPIES(' ',18)
  DUEOUT   = COPIES(' ',8)
  NEXTJOB  = COPIES(' ',9)
  JSTATUS  = COPIES(' ',12)
  HOLDDATE = COPIES(' ',10)
  "TBCREATE" TBL "KEYS(JOBNAME) NAMES(DSN MEMBER JTIME COND MAXRTRY,
      CYCLE DAYS DOM MONTHS DATES WAITFOR WFDS WFANY DUEOUT,
      NEXTJOB JSTATUS HOLDDATE), NOWRITE"

  /*-- load OPENJES.CONTROL into the table --*/
  ADDRESS TSO "ALLOC F(JEDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR JEDD (STEM JC. FINIS"
  ADDRESS TSO "FREE F(JEDD)"

  JOBNAME=''; DSN=''; MEMBER=''; JTIME=''; COND='0000'; MAXRTRY='0'
  CYCLE=''; DAYS=''; DOM=''; MONTHS=''; DATES=''; WAITFOR=''
  WFDS=''; WFANY=''; DUEOUT=''
  NEXTJOB=''; JSTATUS='ACTIVE'; HOLDDATE=''
  HAVEJOB = 0
  DOCN. = 0          /* STEM-WIDE DEFAULTS */
  CMTN. = 0
  PENDN = 0
  HDRN  = 0
  TAILN = 0
  AFTERJOB = 0
  FIRSTJOB = 1

  /*-- DOCN./DOCL. carry each job's DOC= notes through the session. */
  /*-- CMTN./CMTL. do the same for comment and divider lines: a full */
  /*-- rewrite can only re-emit fields held in the ISPF table, so   */
  /*-- comments are captured as pending lines and reattached to the */
  /*-- job that follows them. The leading block becomes HDRL./HDRN.  */
  DO JX = 1 TO JC.0
    JRAW = JC.JX
    JLINE = STRIP(JRAW)
    IF JLINE = '' | LEFT(JLINE,1) = '*' THEN DO
      IF JLINE = '*' & AFTERJOB THEN DO
        AFTERJOB = 0
        ITERATE
      END
      PENDN = PENDN + 1
      PENDL.PENDN = JRAW
      ITERATE
    END
    EQP = POS('=',JLINE)
    IF EQP = 0 THEN ITERATE
    JKEY = TRANSLATE(STRIP(SUBSTR(JLINE,1,EQP-1)))
    JVAL = STRIP(SUBSTR(JLINE,EQP+1))
    IF JKEY = 'JOB' THEN DO
      IF HAVEJOB THEN ADDRESS ISPEXEC "TBADD" TBL
      IF FIRSTJOB THEN DO
        HDRN = PENDN
        DO HI = 1 TO PENDN
          HDRL.HI = PENDL.HI
        END
        FIRSTJOB = 0
      END
      ELSE IF PENDN > 0 THEN DO
        JNAME = JVAL
        CMTN.JNAME = PENDN
        DO CI = 1 TO PENDN
          CMTL.JNAME.CI = PENDL.CI
        END
      END
      PENDN = 0
      JOBNAME=TRANSLATE(JVAL); DSN=''; MEMBER=''; JTIME=''
      COND='0000'; MAXRTRY='0'; CYCLE=''; DAYS=''; DOM=''
      MONTHS=''; DATES=''; WAITFOR=''; WFDS=''; NEXTJOB=''
      WFANY=''; DUEOUT=''
      JSTATUS='ACTIVE'; HOLDDATE=''
      HAVEJOB = 1
      DOCN.JOBNAME = 0
      AFTERJOB = 1
    END
    ELSE DO
      SELECT
        WHEN JKEY = 'DSN'      THEN DSN     = JVAL
        WHEN JKEY = 'MEMBER'   THEN MEMBER  = TRANSLATE(JVAL)
        WHEN JKEY = 'TIME'     THEN JTIME   = JVAL
        WHEN JKEY = 'COND'     THEN COND    = JVAL
        WHEN JKEY = 'MAXRETRY' THEN MAXRTRY = JVAL
        WHEN JKEY = 'CYCLE'    THEN CYCLE   = TRANSLATE(JVAL)
        WHEN JKEY = 'DAYS'     THEN DAYS    = TRANSLATE(JVAL)
        WHEN JKEY = 'DOM'      THEN DOM     = TRANSLATE(JVAL)
        WHEN JKEY = 'MONTHS'   THEN MONTHS  = TRANSLATE(JVAL)
        WHEN JKEY = 'DATES'    THEN DATES   = JVAL
        WHEN JKEY = 'WAITFOR'  THEN WAITFOR   = TRANSLATE(JVAL)
        WHEN JKEY = 'WAITFORDS' THEN WFDS = JVAL
        WHEN JKEY = 'WAITFORANY' THEN WFANY = TRANSLATE(JVAL)
        WHEN JKEY = 'DUEOUT'   THEN DUEOUT  = JVAL
        WHEN JKEY = 'NEXT'     THEN NEXTJOB = TRANSLATE(JVAL)
        WHEN JKEY = 'STATUS'   THEN JSTATUS  = TRANSLATE(JVAL)
        WHEN JKEY = 'HOLDDATE' THEN HOLDDATE = JVAL
        WHEN JKEY = 'DOC'      THEN DO
          DN = DOCN.JOBNAME + 1
          DOCN.JOBNAME = DN
          DOCL.JOBNAME.DN = JVAL
        END
        OTHERWISE NOP
      END
      AFTERJOB = 1
    END
  END
  TAILN = PENDN
  DO TI = 1 TO PENDN
    TAILL.TI = PENDL.TI
  END
  IF HAVEJOB THEN ADDRESS ISPEXEC "TBADD" TBL
  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
  ADDRESS ISPEXEC "TBTOP" TBL

  DO FOREVER
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSJOBP)"
    JEDRC = RC
    ADDRESS ISPEXEC "TBPUT" TBL
    ZCMD = STRIP(ZCMD)
    SCMD = TRANSLATE(STRIP(LCMD))
    LCMD = ''

    /* PF3 (RC=4) saves and exits; do not log it as an error.   */
    /* Check it before line commands so a stale command is gone. */
    IF JEDRC = 4 THEN LEAVE
    /* Genuine TBDISPL errors (RC >= 8) are logged. */
    IF JEDRC > 4 | JEDRC < 0 THEN DO
      CALL OJSLOG '*SYSTEM','ERROR','-',JEDRC,
                  'TBDISPL OJSJOBP 'ZERRSM ZERRLM
      LEAVE
    END

    IF ZCMD = 'ADD' THEN DO
      ADDNEW = ''
      ADDRESS ISPEXEC "DISPLAY PANEL(OJSADDP)"
      IF RC = 0 THEN DO
        NEWN = TRANSLATE(STRIP(ADDNEW))
        IF NEWN <> '' THEN DO
          /* build the row BEFORE TBBOTTOM so the current row's */
          /* variables cannot overwrite the new key             */
          JOBNAME=NEWN
          DSN=''; MEMBER=''; JTIME=''; COND='0000'
          MAXRTRY='0'; CYCLE=''; DAYS=''; DOM=''; MONTHS=''; DATES=''
          WAITFOR=''; WFDS=''; WFANY=''; DUEOUT=''
          NEXTJOB=''; JSTATUS='ACTIVE'
          HOLDDATE=''
          ADDRESS ISPEXEC "TBADD" TBL
          IF RC = 0 THEN DO
            /* TBADD may place the row before the current row; walk  */
            /* the table so OJSJOBE edits the job just created.      */
            ADDRESS ISPEXEC "TBTOP" TBL
            DO FOREVER
              ADDRESS ISPEXEC "TBSKIP" TBL
              IF RC <> 0 THEN LEAVE
              IF JOBNAME = NEWN THEN LEAVE
            END
            CALL EDITROW
          END
          ELSE
            CALL OJSLOG '*SYSTEM','ERROR','-',RC,'TBADD 'JOBNAME
        END
      END
      ITERATE
    END

    IF ZCMD = 'DEL' | SCMD = 'D' THEN DO
      ADDRESS ISPEXEC "TBDELETE" TBL
      IF RC > 0 THEN
        CALL OJSLOG '*SYSTEM','ERROR','-',RC,'TBDELETE FAILED'
      ITERATE
    END

    IF SCMD = 'E' | SCMD = 'S' THEN DO
      CALL EDITROW
      ITERATE
    END
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"

  CALL REWRITECONTROL

  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* EDITROW - DISPLAY OJSJOBE FOR THE CURRENT TABLE ROW AND SAVE IT */
/*================================================================= */
EDITROW:
  ADDRESS ISPEXEC "DISPLAY PANEL(OJSJOBE)"
  IF RC = 0 THEN
    ADDRESS ISPEXEC "TBPUT" TBL
  ELSE
    ADDRESS ISPEXEC "TBGET" TBL
RETURN

/*================================================================= */
/* REWRITECONTROL - REBUILD OPENJES.CONTROL FROM THE EDITED TABLE */
/*================================================================= */
REWRITECONTROL:
  ADDRESS ISPEXEC "TBTOP" TBL
  OC.0 = 0
  DO HI = 1 TO HDRN
    OC.0 = OC.0 + 1
    OJSIDX = OC.0
    OC.OJSIDX = HDRL.HI
  END
  DO FOREVER
    ADDRESS ISPEXEC "TBSKIP" TBL
    IF RC > 0 THEN LEAVE
    IF JOBNAME = '' THEN ITERATE
    CN = CMTN.JOBNAME
    DO CI = 1 TO CN
      OC.0 = OC.0 + 1
      OJSIDX = OC.0
      OC.OJSIDX = CMTL.JOBNAME.CI
    END

    /*-- JCL existence check - a job pointing at a DSN(MEMBER) that */
    /*-- doesn't exist is a dangling reference that would only surf */
    /*-- as a submit failure much later, at OJSCHED's own run time. */
    /*-- Catch it here instead, and offer a starter stub so definin */
    /*-- brand-new custom job doesn't require switching to ISPF Edi */
    /*-- first just to have something for it to point at. */
    EFFDSN = DSN;    IF EFFDSN = '' THEN EFFDSN = 'USER.JCL'
    EFFMEM = MEMBER; IF EFFMEM = '' THEN EFFMEM = JOBNAME
    IF SYSDSN(EFFDSN'('EFFMEM')') <> 'OK' THEN DO
      ZPRMJOB = JOBNAME
      ZPRMTXT = 'JCL NOT FOUND - YES=CREATE STUB, BLANK=SAVE'
      ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
      IF RC = 0 & TRANSLATE(STRIP(PRMVAL)) = 'YES' THEN
        CALL MAKESTUB JOBNAME, EFFDSN, EFFMEM
    END

    OC.0 = OC.0 + 1; OJSIDX = OC.0;  OC.OJSIDX = 'JOB='JOBNAME
    IF DSN     <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DSN='DSN
    END
    IF MEMBER  <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='MEMBER='MEMBER
    END
    IF JTIME   <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='TIME='JTIME
    END
    IF CYCLE   <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='CYCLE='CYCLE
    END
    IF DAYS    <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DAYS='DAYS
    END
    IF DOM     <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DOM='DOM
    END
    IF MONTHS  <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='MONTHS='MONTHS
    END
    IF DATES   <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DATES='DATES
    END
    IF NEXTJOB <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='NEXT='NEXTJOB
    END
    IF COND    <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='COND='COND
    END
    IF MAXRTRY <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='MAXRETRY='MAXRTRY
    END
    IF WAITFOR <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='WAITFOR='WAITFOR
    END
    IF WFDS <> '' THEN DO
      OC.0=OC.0+1; OJSIDX = OC.0;  OC.OJSIDX='WAITFORDS='WFDS
    END
    IF WFANY <> '' THEN DO
      OC.0=OC.0+1; OJSIDX = OC.0;  OC.OJSIDX='WAITFORANY='WFANY
    END
    IF DUEOUT  <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DUEOUT='DUEOUT
    END
    IF JSTATUS <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='STATUS='JSTATUS
    END
    IF JSTATUS = 'HELD' & HOLDDATE <> '' THEN DO
      OC.0=OC.0+1; OJSIDX = OC.0;  OC.OJSIDX='HOLDDATE='HOLDDATE
    END
    DN = DOCN.JOBNAME
    IF DN > 0 THEN DO DI = 1 TO DN
      OC.0 = OC.0 + 1
      OJSIDX = OC.0
      OC.OJSIDX = 'DOC='DOCL.JOBNAME.DI
    END
    OC.0 = OC.0 + 1; OJSIDX = OC.0;  OC.OJSIDX = '*'
  END
  DO TI = 1 TO TAILN
    OC.0 = OC.0 + 1
    OJSIDX = OC.0
    OC.OJSIDX = TAILL.TI
  END

  ADDRESS TSO "ALLOC F(JEWDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO" OC.0 "DISKW JEWDD (STEM OC. FINIS"
  ADDRESS TSO "FREE F(JEWDD)"
RETURN

/*================================================================= */
/* MAKESTUB - WRITE A MINIMAL STARTER JCL MEMBER SO A BRAND-NEW CUS */
/*            JOB HAS SOMETHING TO POINT AT. STANDARD TSO/PDS BEHAV */
/*            CREATES THE NEW MEMBER AS PART OF THE WRITE - THE TAR */
/*            DATASET (E.G. USER.JCL) MUST ALREADY EXIST AS A PDS; */
/*            THE MEMBER ITSELF IS NEW. */
/*================================================================= */
MAKESTUB:
  PARSE ARG SJOB, SDSN, SMEM
  STUB.1 = '//'LEFT(SJOB,8) "JOB (OJS),'CUSTOM JOB',CLASS=A,MSGCLASS=A"
  STUB.2 = '//*------------------------------------------------*'
  STUB.3 = '//* STARTER STUB - GENERATED BY OJSJOBED.          *'
  STUB.4 = '//* REPLACE STEP1 WITH THE ACTUAL WORK.            *'
  STUB.5 = '//*------------------------------------------------*'
  STUB.6 = '//STEP1    EXEC PGM=IEFBR14'
  ADDRESS TSO "ALLOC F(JESTUBD) DSN("SDSN"("SMEM")) SHR REUSE"
  ADDRESS TSO "EXECIO 6 DISKW JESTUBD (STEM STUB. FINIS"
  WRC = RC
  ADDRESS TSO "FREE F(JESTUBD)"
  IF WRC = 0 THEN
    CALL OJSLOG SJOB, 'STUBGEN', , ,
                'STARTER JCL STUB CREATED IN' SDSN'('SMEM')'
RETURN
./ ADD NAME=OJSMONX,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSMONX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job monitor / queue screen - CA-7 style. Joins */
/*            OPENJES.STATE with OPENJES.CONTROL and displays a */
/*            scrollable table via OJSMONP, now including CA-7's */
/*            own queue-maintenance vocabulary: */
/* */
/*            Each job is classified into a QUEUE code: */
/*              REQ  - PENDING, waiting on an unmet WAITFOR= */
/*              RDY  - PENDING, no unmet dependency (time/cycle-onl */
/*                     or its predecessor already completed) */
/*              ACT  - currently RUNNING */
/*              DONE - COMPLETE */
/*              FAIL - FAILED */
/*              HLD  - control-table STATUS=HELD */
/*              CNCL - control-table STATUS=CANCELLED */
/*            HLD/CNCL are checked first and override the run-state */
/*            classification, since a held/cancelled job's next run */
/*            is suspended regardless of dependency state. */
/* */
/*            PRIMARY commands (typed on COMMAND ===>): */
/*              LQ                    - show all jobs (clear filter */
/*              LQ,Q=REQ|RDY|ACT|...  - show only that queue */
/*              LQ,REQ  (etc.)        - same, shorthand without Q= */
/*              LQ,JOB=jobname        - show only that job */
/*              RQMTS,JOB=jobname     - requirements display for a */
/* */
/*            Line commands (typed in the CMD column, then Enter): */
/*              D  = DEMAND     - force this job to run now */
/*              H  = HOLD       - suspend the next scheduled run; */
/*                                prompts for an optional expiry da */
/*              R  = RELEASE    - resume a held job */
/*              CX = CANCEL     - cancel the next scheduled run */
/*              RR = RERUN      - override and queue N runs */
/*              RT = RERUN/TOP  - reset this job's whole downstream */
/*                                chain and resubmit it */
/*              FC = FORCE CMP  - mark COMPLETE without running it */
/*              RQ = REQMTS     - requirements display (same as the */
/*                                RQMTS primary command, for this r */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSMTBL'

  /*-- read control table: DSN/MEMBER/WAITFOR/TIME/CYCLE/STATUS --*/
  ADDRESS TSO "ALLOC F(MXCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR MXCDD (STEM MC. FINIS"
  ADDRESS TSO "FREE F(MXCDD)"

  CN = 0
  DO MX = 1 TO MC.0
    MLINE = STRIP(MC.MX)
    IF MLINE = '' | LEFT(MLINE,1) = '*' THEN ITERATE
    EQP = POS('=',MLINE)
    IF EQP = 0 THEN ITERATE
    MKEY = TRANSLATE(STRIP(SUBSTR(MLINE,1,EQP-1)))
    MVAL = STRIP(SUBSTR(MLINE,EQP+1))
    IF MKEY = 'JOB' THEN DO
      CN = CN + 1
      CNAME.CN = TRANSLATE(MVAL)
      CDSN.CN = ''; CMEM.CN = ''; CWAIT.CN = ''; CTIME.CN = ''
      CCYCLE.CN = ''; CCTLST.CN = 'ACTIVE'
      CDAYS.CN = ''; CDOM.CN = ''; CMONTHS.CN = ''; CDATES.CN = ''
      CFREQ.CN = ''; CWAITDS.CN = ''; CWAITANY.CN = ''; CDUEOUT.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF MKEY = 'DSN'       THEN CDSN.CN    = MVAL
      IF MKEY = 'MEMBER'    THEN CMEM.CN    = TRANSLATE(MVAL)
      IF MKEY = 'WAITFOR'   THEN CWAIT.CN   = TRANSLATE(MVAL)
      IF MKEY = 'WAITFORDS' THEN CWAITDS.CN = MVAL
      IF MKEY = 'WAITFORANY' THEN CWAITANY.CN = TRANSLATE(MVAL)
      IF MKEY = 'DUEOUT'    THEN CDUEOUT.CN = MVAL
      IF MKEY = 'TIME'      THEN CTIME.CN   = MVAL
      IF MKEY = 'CYCLE'     THEN CCYCLE.CN  = TRANSLATE(MVAL)
      IF MKEY = 'DAYS'      THEN CDAYS.CN   = TRANSLATE(MVAL)
      IF MKEY = 'DOM'       THEN CDOM.CN    = TRANSLATE(MVAL)
      IF MKEY = 'MONTHS'    THEN CMONTHS.CN = TRANSLATE(MVAL)
      IF MKEY = 'DATES'     THEN CDATES.CN  = MVAL
      IF MKEY = 'FREQ'      THEN CFREQ.CN   = TRANSLATE(MVAL)
      IF MKEY = 'STATUS'    THEN CCTLST.CN  = TRANSLATE(MVAL)
    END
  END

  /*-- normalize legacy FREQ=/DAYS=-without-CYCLE= onto CYCLE=, */
  /*-- mirroring OJSCHED's own normalization so this screen's real- */
  /*-- time-eligibility check (below) agrees with what OJSCHED will */
  /*-- actually do */
  DO CX = 1 TO CN
    IF CCYCLE.CX = '' THEN DO
      IF CFREQ.CX = 'DAILY' THEN CCYCLE.CX = 'DAILY'
      ELSE IF CFREQ.CX = 'MONTHEND' THEN DO
        CCYCLE.CX = 'MONTHLY'
        CDOM.CX   = 'LAST'
      END
      ELSE IF CDAYS.CX <> '' THEN CCYCLE.CX = 'WEEKLY'
    END
  END

  /*-- read state table --*/
  ADDRESS TSO "ALLOC F(MXSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR MXSDD (STEM MS. FINIS"
  ADDRESS TSO "FREE F(MXSDD)"

  SN = 0
  DO MSX = 1 TO MS.0
    SL = STRIP(MS.MSX)
    IF SL = '' THEN ITERATE
    SN = SN + 1
    PARSE VAR SL SNAME.SN SRUNST.SN . SLASTRC.SN SJOBID.SN SDATE.SN,
                 STIME.SN SLEFT.SN SLTYPE.SN
    IF SLEFT.SN = '' THEN SLEFT.SN = 0
  END

  /*-- build the full in-memory job list: name, dsn/member display, */
  /*-- run state, JES id, last run date/time, RC, runs-left, and th */
  /*-- CA-7-style QUEUE classification */
  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  /* SSCN (scheduled scan) window, in minutes - a   */
  LOOKAHEAD = 60
                      /* time-triggered job due within this many */
                      /* minutes shows queue SCAN instead of REQ. T */
                      /* HERE - this is a display-only preview wind */
                      /* it does not change when OJSCHED actually f */
                      /* the job (still the exact TIME= match, unch */

  ALLCNT = 0
  DO SX = 1 TO SN
    NM = SNAME.SX
    ALLCNT = ALLCNT + 1
    ALLNAME.ALLCNT  = NM
    ALLJOBID.ALLCNT = SJOBID.SX
    ALLRUNST.ALLCNT = SRUNST.SX
    ALLDATE.ALLCNT  = SDATE.SX
    ALLTIME.ALLCNT  = STIME.SX
    ALLRC.ALLCNT    = SLASTRC.SX
    ALLLEFT.ALLCNT  = SLEFT.SX

    ALLDSN.ALLCNT  = ''
    ALLLTYPE.ALLCNT = SLTYPE.SX
    CTLST = 'ACTIVE'; CWAITV = ''; CWAITDSV = ''; CWAITANYV = ''
    CDUEOUTV = ''
    CTIMEV = ''; CCYCLEV = ''; CDAYSV = ''; CDOMV = ''; CMONTHSV = ''
    CDATESV = ''
    DO CX = 1 TO CN
      IF CNAME.CX = NM THEN DO
        MEMDISP = CMEM.CX;  IF MEMDISP = '' THEN MEMDISP = NM
        ALLDSN.ALLCNT = CDSN.CX
        CTLST    = CCTLST.CX
        CWAITV   = CWAIT.CX
        CWAITDSV = CWAITDS.CX
        CWAITANYV = CWAITANY.CX
        CDUEOUTV = CDUEOUT.CX
        CTIMEV   = CTIME.CX
        CCYCLEV  = CCYCLE.CX
        CDAYSV   = CDAYS.CX
        CDOMV    = CDOM.CX
        CMONTHSV = CMONTHS.CX
        CDATESV  = CDATES.CX
        LEAVE
      END
    END

    /*-- JOBTYPE: AUTO (has some automatic trigger of its own) or R */
    /*-- (on-request only - never fires except by DEMAND/RERUN/FORC */
    IF CTIMEV <> '' | CWAITDSV <> '' | CWAITV <> '' | CWAITANYV <> '',
       THEN ALLTYPE.ALLCNT = 'AUTO'
    ELSE ALLTYPE.ALLCNT = 'RUN'

    /*-- classify into the CA-7 queue code --*/
    IF CTLST = 'HELD' THEN QC = 'HLD'
    ELSE IF CTLST = 'CANCELLED' THEN QC = 'CNCL'
    ELSE IF SRUNST.SX = 'RUNNING' THEN QC = 'ACT'
    ELSE IF SRUNST.SX = 'COMPLETE' THEN QC = 'DONE'
    ELSE IF SRUNST.SX = 'FAILED' THEN QC = 'FAIL'
    ELSE DO   /* PENDING (or blank/unknown, treated the same way) */
      /*-- track TIME/CYCLE, WAITFORDS=, WAITFOR=, and WAITFORANY= */
      /*-- conditions SEPARATELY (not just one combined flag) so a */
      /*-- blocked ONLY by "TIME hasn't arrived yet" can be told ap */
      /*-- from one blocked by a missing dataset or an incomplete */
      /*-- predecessor - that distinction is what SSCN (scheduled s */
      /*-- needs: a preview of jobs whose trigger will fire soon, n */
      /*-- just "not due right now for any reason at all." */
      TIMEOK = 1; TIMENOTYET = 0; MINSAWAY = -1
      DSOK = 1; JOBOK = 1; ANYOK = 1

      IF CTIMEV <> '' THEN DO
        IF OJSCYC(CCYCLEV, CDAYSV, CDOMV, CMONTHSV, CDATESV) = 0 THEN
          /* wrong day entirely - never SCAN */
          TIMEOK = 0
        ELSE IF NOWHHMM < CTIMEV THEN DO
          TIMEOK = 0
          TIMENOTYET = 1
          NOWMIN = SUBSTR(NOWHHMM,1,2)*60 + SUBSTR(NOWHHMM,3,2)
          TRGMIN = SUBSTR(CTIMEV,1,2)*60 + SUBSTR(CTIMEV,3,2)
          MINSAWAY = TRGMIN - NOWMIN
        END
      END

      IF CWAITDSV <> '' THEN DO
        CDSLIST = TRANSLATE(CWAITDSV,' ',',')
        DO DI = 1 TO WORDS(CDSLIST)
          DSNCHK = WORD(CDSLIST,DI)
          IF SYSDSN(DSNCHK) <> 'OK' THEN DSOK = 0
        END
      END

      IF CWAITV <> '' THEN DO
        CWLIST = TRANSLATE(CWAITV,' ',',')
        DO WI = 1 TO WORDS(CWLIST)
          WNAME = WORD(CWLIST,WI)
          PREDSTAT = ''
          DO PX = 1 TO SN
            IF SNAME.PX = WNAME THEN DO
              PREDSTAT = SRUNST.PX
              LEAVE
            END
          END
          IF PREDSTAT <> 'COMPLETE' THEN JOBOK = 0
        END
      END

      IF CWAITANYV <> '' THEN DO
        ANYLIST = TRANSLATE(CWAITANYV,' ',',')
        ANYHIT = 0
        DO WI = 1 TO WORDS(ANYLIST)
          WNAME = WORD(ANYLIST,WI)
          PREDSTAT = ''
          DO PX = 1 TO SN
            IF SNAME.PX = WNAME THEN DO
              PREDSTAT = SRUNST.PX
              LEAVE
            END
          END
          IF PREDSTAT = 'COMPLETE' THEN ANYHIT = 1
        END
        ANYOK = ANYHIT
      END

      IF TIMEOK & DSOK & JOBOK & ANYOK THEN QC = 'RDY'
      ELSE IF DSOK & JOBOK & ANYOK & TIMENOTYET & MINSAWAY >= 0,
              & MINSAWAY <= LOOKAHEAD THEN QC = 'SCAN'
      ELSE QC = 'REQ'
    END

    /*-- LATE overlay: a job that's still running or hasn't reached */
    /*-- terminal state, past its DUEOUT= deadline, shows LATE inst */
    /*-- of whatever it would otherwise show. Never overrides HLD/C */
    /*-- (explicit operator holds) or DONE/FAIL (already resolved). */
    IF CDUEOUTV <> '' THEN DO
      IF (QC = 'ACT' | QC = 'REQ' | QC = 'RDY' | QC = 'SCAN'),
         & NOWHHMM > CDUEOUTV THEN QC = 'LATE'
    END

    ALLQUEUE.ALLCNT = QC
  END

  /*-- initial filter: none (show everything) --*/
  FILTMODE = ''
  FILTVAL  = ''
  FILTMSG  = 'ALL JOBS'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDTABLE

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSMONP)"
    MXRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF MXRC > 0 THEN DO               /* PF3/END or TBDISPL error    */
      IF MXRC > 4 THEN
        CALL OJSLOG '*SYSTEM','ERROR','-',MXRC,'TBDISPL OJSMONP'
      LEAVE
    END

    /*-- process any line commands entered this screen --*/
    ADDRESS ISPEXEC "TBTOP" TBL
    DO FOREVER
      ADDRESS ISPEXEC "TBSKIP" TBL
      IF RC > 0 | RC < 0 THEN LEAVE
      IF LCMD = '' THEN ITERATE
      LCMD = TRANSLATE(STRIP(LCMD))

      SELECT
        WHEN LCMD = 'D' THEN DO
          RESULT = OJSDEMND(JOBNAME)
          PARSE VAR RESULT . JOBID
          JSTAT = 'RUNNING'
          JQUE  = 'ACT'
        END

        WHEN LCMD = 'H' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT = 'HOLD UNTIL DATE (YYYYMMDD) - BLANK = INDEFINITE'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 THEN DO
            CALL OJSHOLDR JOBNAME, 'HELD', STRIP(PRMVAL)
            JQUE = 'HLD'
          END
        END

        WHEN LCMD = 'R' THEN DO
          CALL OJSHOLDR JOBNAME, 'ACTIVE'
          JQUE = 'RDY'
        END

        WHEN LCMD = 'CX' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT='TYPE YES TO CONFIRM CANCEL - STOPS ALL FUTURE RUNS'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 & TRANSLATE(STRIP(PRMVAL)) = 'YES' THEN DO
            CALL OJSHOLDR JOBNAME, 'CANCELLED'
            JQUE = 'CNCL'
          END
        END

        WHEN LCMD = 'RR' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT = 'NUMBER OF TIMES TO RUN (DEFAULT 1)'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 THEN DO
            RESULT = OJSRERUN(JOBNAME, STRIP(PRMVAL))
            PARSE VAR RESULT . JOBID
            JSTAT = 'RUNNING'
            JQUE  = 'ACT'
          END
        END

        WHEN LCMD = 'RT' THEN DO
          RESULT = OJSRRTOP(JOBNAME)
          PARSE VAR RESULT . JOBID
          JSTAT = 'RUNNING'
          JQUE  = 'ACT'
        END

        WHEN LCMD = 'FC' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT = 'TYPE YES TO CONFIRM FORCE COMPLETE - NO JCL RUNS'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 & TRANSLATE(STRIP(PRMVAL)) = 'YES' THEN DO
            CALL OJSFORCE JOBNAME
            JSTAT = 'COMPLETE'
            JRC     = '0000'
            JQUE  = 'DONE'
          END
        END

        WHEN LCMD = 'RQ' THEN
          CALL SHOWRQMTS JOBNAME

        OTHERWISE NOP
      END

      LCMD = ''
      ADDRESS ISPEXEC "TBPUT" TBL
      CALL SYNCALL JOBNAME    /* keep the master list in step, so a  */
                               /* later re-filter shows current dat */
    END

    /*-- now handle any primary command entered this screen --*/
    IF CMD = 'LQ' | LEFT(CMD,3) = 'LQ,' | LEFT(CMD,3) = 'LQ ' THEN
      CALL HANDLELQ CMD
    ELSE IF CMD = 'RQMTS' | LEFT(CMD,6) = 'RQMTS,' |,
      LEFT(CMD,6) = 'RQMTS ' THEN
      CALL HANDLERQMTS CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* BUILDTABLE - (RE)CREATE OJSMTBL FROM THE ALL* ARRAYS, APPLYING T */
/*              CURRENT FILTMODE/FILTVAL */
/*================================================================= */
BUILDTABLE:
  "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL

  /* ISPF creates table variables at their current REXX length.   */
  /* Pre-size them so long names / data sets are not cut at 8.     */
  JOBNAME = COPIES(' ',11)
  LCMD    = COPIES(' ',5)
  JQUE    = COPIES(' ',5)
  JTY     = COPIES(' ',5)
  JOBID   = COPIES(' ',9)
  JSTAT   = COPIES(' ',8)
  JDSN    = COPIES(' ',14)
  JDT     = COPIES(' ',9)
  JTM     = COPIES(' ',7)
  JRC     = COPIES(' ',5)
  JLEFT   = COPIES(' ',6)
  ADDRESS ISPEXEC "TBCREATE" TBL "KEYS(JOBNAME) NAMES(LCMD JQUE,
      JTY JOBID JSTAT JDSN JDT JTM JRC JLEFT) NOWRITE"

  DO AX = 1 TO ALLCNT
    MATCH = 1
    IF FILTMODE = 'JOB' THEN
      MATCH = (ALLNAME.AX = FILTVAL)
    ELSE IF FILTMODE = 'Q' THEN
      MATCH = (ALLQUEUE.AX = FILTVAL)

    IF MATCH THEN DO
      JOBNAME = ALLNAME.AX
      JQUE  = ALLQUEUE.AX
      JTY   = ALLTYPE.AX
      JOBID   = ALLJOBID.AX
      JSTAT = ALLRUNST.AX
      JDSN    = ALLDSN.AX
      JDT   = ALLDATE.AX
      JTM   = ALLTIME.AX
      JRC     = ALLRC.AX
      JLEFT   = ALLLEFT.AX
      LCMD    = ''
      ADDRESS ISPEXEC "TBADD" TBL
    END
  END
RETURN

/*================================================================= */
/* SYNCALL - PUSH A JUST-CHANGED ROW'S FIELDS BACK INTO THE ALL* MA */
/*================================================================= */
SYNCALL:
  PARSE ARG SNM
  DO AX = 1 TO ALLCNT
    IF ALLNAME.AX = SNM THEN DO
      ALLQUEUE.AX  = JQUE
      ALLJOBID.AX  = JOBID
      ALLRUNST.AX  = JSTAT
      ALLRC.AX     = JRC
      ALLLEFT.AX   = JLEFT
      LEAVE
    END
  END
RETURN

/*================================================================= */
/* HANDLELQ - PARSE AND APPLY AN "LQ" PRIMARY COMMAND */
/*================================================================= */
HANDLELQ:
  PARSE ARG LQCMD
  LQCMD2 = TRANSLATE(LQCMD, ' ', ',')
  PARSE VAR LQCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL = '' THEN DO
    FILTMODE = ''; FILTVAL = ''; FILTMSG = 'ALL JOBS'
  END
  ELSE IF LEFT(QUAL,4) = 'JOB=' THEN DO
    FILTVAL = SUBSTR(QUAL,5)
    FILTMODE = 'JOB'; FILTMSG = 'JOB='FILTVAL
  END
  ELSE DO
    IF LEFT(QUAL,2) = 'Q=' THEN FILTVAL = SUBSTR(QUAL,3)
    ELSE FILTVAL = QUAL
    FILTMODE = 'Q'; FILTMSG = 'QUEUE='FILTVAL
  END

  CALL BUILDTABLE
RETURN

/*================================================================= */
/* HANDLERQMTS - PARSE "RQMTS,JOB=name" AND SHOW THE REQUIREMENTS */
/*               DISPLAY FOR THAT JOB */
/*================================================================= */
HANDLERQMTS:
  PARSE ARG RQCMD
  RQCMD2 = TRANSLATE(RQCMD, ' ', ',')
  PARSE VAR RQCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))
  IF LEFT(QUAL,4) = 'JOB=' THEN RQJOBNM = SUBSTR(QUAL,5)
  ELSE RQJOBNM = QUAL
  IF RQJOBNM = '' THEN RETURN
  CALL SHOWRQMTS RQJOBNM
RETURN

/*================================================================= */
/* SHOWRQMTS - BUILD AND DISPLAY THE REQUIREMENTS EXPLANATION FOR O */
/*             JOB (WHY IT IS IN ITS CURRENT QUEUE) */
/*================================================================= */
SHOWRQMTS:
  PARSE ARG RQNAME
  RQNAME = TRANSLATE(STRIP(RQNAME))

  FOUND = 0
  DO AX = 1 TO ALLCNT
    IF ALLNAME.AX = RQNAME THEN DO
      FOUND = 1
      RQJOB = ALLNAME.AX
      RQQ   = ALLQUEUE.AX
      LEAVE
    END
  END
  IF FOUND = 0 THEN DO
    RQJOB = RQNAME
    RQQ   = '?'
    RQTXT1 = 'JOB NOT FOUND IN OPENJES.STATE - RUN THE SCHEDULER'
    RQTXT2 = 'AT LEAST ONCE SO EVERY CONTROL-TABLE JOB GETS A ROW.'
    RQTXT3 = ''
    ADDRESS ISPEXEC "DISPLAY PANEL(OJSRQD)"
    RETURN
  END

  MYWAIT = ''; MYTIME = ''; MYCYCLE = ''; MYWAITDS = ''
  MYDAYS = ''; MYDOM = ''; MYMONTHS = ''; MYDATES = ''
  MYWAITANY = ''; MYDUEOUT = ''
  DO CX = 1 TO CN
    IF CNAME.CX = RQNAME THEN DO
      MYWAIT = CWAIT.CX; MYTIME = CTIME.CX; MYCYCLE = CCYCLE.CX
      MYWAITDS = CWAITDS.CX
      MYWAITANY = CWAITANY.CX; MYDUEOUT = CDUEOUT.CX
      MYDAYS = CDAYS.CX; MYDOM = CDOM.CX; MYMONTHS = CMONTHS.CX
      MYDATES = CDATES.CX
      LEAVE
    END
  END

  IF RQQ = 'HLD' THEN DO
    RQTXT1 = 'JOB IS HELD - NEXT SCHEDULED RUN IS SUSPENDED.'
    RQTXT2 = 'RELEASE IT (LINE COMMAND R) TO MAKE IT ELIGIBLE AGAIN.'
    RQTXT3 = ''
  END
  ELSE IF RQQ = 'CNCL' THEN DO
    RQTXT1 = 'JOB IS CANCELLED - NEXT SCHEDULED RUN WILL NOT OCCUR.'
    RQTXT2 = 'SET IT ACTIVE AGAIN VIA THE JOB DEFINITION SCREEN.'
    RQTXT3 = ''
  END
  ELSE IF RQQ = 'LATE' THEN DO
    RQTXT1='PAST ITS DUE-OUT TIME (DUEOUT='MYDUEOUT', NOW='NOWHHMM').'
    RQTXT2 = 'THIS JOB SHOULD HAVE STARTED OR FINISHED BY NOW.'
    RQTXT3 = 'REAL CA-7 CALLS THIS "LATE" - SEE doc/CA7-FIDELITY.md.'
  END
  ELSE IF MYWAIT = '' & MYWAITDS = '' & MYTIME = '' & MYWAITANY = '',
     THEN DO
    RQTXT1 = 'NO TRIGGER CONDITIONS AT ALL - NEVER FIRES ON ITS OWN.'
    RQTXT2 = 'ONLY DEMAND, RERUN, OR FORCE COMPLETE CAN MOVE THIS JOB.'
    RQTXT3 = ''
  END
  ELSE DO
    /*-- a job may combine time/cycle, dataset, and job-dependency */
    /*-- requirements - report on whichever are actually present */
    LINE1 = ''; LINE2 = ''; ALLGOOD = 1

    IF MYTIME <> '' THEN DO
      MYELIGT = (NOWHHMM >= MYTIME)
      MYELIGC = OJSCYC(MYCYCLE, MYDAYS, MYDOM, MYMONTHS, MYDATES)
      LINE1 = LINE1 'TIME='MYTIME'/'MYCYCLE
      IF MYELIGT = 0 THEN DO
        NOWMIN = SUBSTR(NOWHHMM,1,2)*60 + SUBSTR(NOWHHMM,3,2)
        TRGMIN = SUBSTR(MYTIME,1,2)*60 + SUBSTR(MYTIME,3,2)
        LINE2 = LINE2 'TIME NOT YET ARRIVED (NOW='NOWHHMM',',
                (TRGMIN-NOWMIN) 'MIN AWAY).'
        ALLGOOD = 0
      END
      ELSE IF MYELIGC = 0 THEN DO
        LINE2 = LINE2 'CYCLE DOES NOT MATCH TODAY.'
        ALLGOOD = 0
      END
    END

    IF MYWAITDS <> '' THEN DO
      MYDSLIST = TRANSLATE(MYWAITDS,' ',',')
      DSOUT = ''
      DO DI = 1 TO WORDS(MYDSLIST)
        DSNCHK = WORD(MYDSLIST,DI)
        IF SYSDSN(DSNCHK) <> 'OK' THEN DSOUT = DSOUT DSNCHK
      END
      LINE1 = LINE1 'DSN:'MYWAITDS
      IF DSOUT <> '' THEN DO
        LINE2 = LINE2 'MISSING DATASET(S):' STRIP(DSOUT)
        ALLGOOD = 0
      END
    END

    IF MYWAIT <> '' THEN DO
      MYWLIST = TRANSLATE(MYWAIT,' ',',')
      OUTSTAND = ''
      DO WI = 1 TO WORDS(MYWLIST)
        WNAME = WORD(MYWLIST,WI)
        PREDRUNST = '?'
        DO AX = 1 TO ALLCNT
          IF ALLNAME.AX = WNAME THEN DO
            PREDRUNST = ALLRUNST.AX
            LEAVE
          END
        END
        IF PREDRUNST <> 'COMPLETE' THEN OUTSTAND = OUTSTAND WNAME
      END
      LINE1 = LINE1 'JOB(ALL):'MYWAIT
      IF OUTSTAND <> '' THEN DO
        LINE2 = LINE2 'STILL RUNNING/PENDING:' STRIP(OUTSTAND)
        ALLGOOD = 0
      END
    END

    IF MYWAITANY <> '' THEN DO
      ANYWLIST = TRANSLATE(MYWAITANY,' ',',')
      ANYSTAT = ''; ANYSATIS = 0
      DO WI = 1 TO WORDS(ANYWLIST)
        WNAME = WORD(ANYWLIST,WI)
        PREDRUNST = '?'
        DO AX = 1 TO ALLCNT
          IF ALLNAME.AX = WNAME THEN DO
            PREDRUNST = ALLRUNST.AX
            LEAVE
          END
        END
        ANYSTAT = ANYSTAT WNAME'('PREDRUNST')'
        IF PREDRUNST = 'COMPLETE' THEN ANYSATIS = 1
      END
      LINE1 = LINE1 'JOB(ANY):'MYWAITANY
      IF ANYSATIS = 0 THEN DO
        LINE2 = LINE2 'NONE YET COMPLETE (NEED ANY ONE OF):'
        LINE2 = LINE2 STRIP(ANYSTAT)
        ALLGOOD = 0
      END
    END

    RQTXT1 = 'REQUIRES -' STRIP(LINE1)
    IF ALLGOOD THEN DO
      RQTXT2 = ''
      RQTXT3 = 'ALL CONDITIONS MET - READY TO SUBMIT.'
    END
    ELSE DO
      RQTXT2 = STRIP(LINE2)
      IF RQQ = 'SCAN' THEN
        RQTXT3 = 'SSCN: COMING UP SOON - WITHIN THE' LOOKAHEAD,
                 'MINUTE SCAN WINDOW.'
      ELSE
        RQTXT3 = 'REMAINS IN REQ UNTIL ALL OF THE ABOVE ARE SATISFIED.'
    END
  END

  ADDRESS ISPEXEC "DISPLAY PANEL(OJSRQD)"
RETURN
./ ADD NAME=OJSRERUN,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSRERUN */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "RERUN"/requeue equivalent - override a job's */
/*            current run status (COMPLETE, FAILED, or CANCELLED) */
/*            and submit it immediately, optionally queuing it to */
/*            execute N times in a row before its dependents are */
/*            allowed to fire (OJSCHED decrements the count on each */
/*            successful completion; see REQCNT handling there). */
/* */
/*            External function - called as: */
/*              OJSRERUN(jobname [,count]) */
/*            count defaults to 1 if omitted, blank, or not a */
/*            positive whole number. */
/* */
/* RETURNS  : "rc jesid"  (same convention as OJSSUB) */
/*            rc = 8 if the job name was not found in the control */
/*            table at all. */
/*********************************************************************/

  ARG RJNAME, RCOUNT
  RJNAME = TRANSLATE(STRIP(RJNAME))
  RCOUNT = STRIP(RCOUNT)
  IF RCOUNT = '' THEN RCOUNT = 1
  IF DATATYPE(RCOUNT,'W') = 0 THEN RCOUNT = 1
  IF RCOUNT < 1 THEN RCOUNT = 1

  /*-- look up DSN/MEMBER for this job in the control table --*/
  ADDRESS TSO "ALLOC F(RRCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RRCDD (STEM RC. FINIS"
  ADDRESS TSO "FREE F(RRCDD)"

  DDSN = ''; DMEM = ''; FOUNDJOB = 0
  INBLOCK = 0
  DO RX = 1 TO RC.0
    RLINE = STRIP(RC.RX)
    IF RLINE = '' | LEFT(RLINE,1) = '*' THEN ITERATE
    EQP = POS('=',RLINE)
    IF EQP = 0 THEN ITERATE
    RKEY = TRANSLATE(STRIP(SUBSTR(RLINE,1,EQP-1)))
    RVAL = STRIP(SUBSTR(RLINE,EQP+1))
    IF RKEY = 'JOB' THEN DO
      INBLOCK = (TRANSLATE(RVAL) = RJNAME)
      IF INBLOCK THEN FOUNDJOB = 1
    END
    ELSE IF INBLOCK THEN DO
      IF RKEY = 'DSN'    THEN DDSN = RVAL
      IF RKEY = 'MEMBER' THEN DMEM = TRANSLATE(RVAL)
    END
  END
  IF FOUNDJOB = 0 THEN RETURN '8 '

  IF DDSN = '' THEN DDSN = 'USER.JCL'
  IF DMEM = '' THEN DMEM = RJNAME

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)

  SUBRESULT = OJSSUB(RJNAME, DDSN, DMEM)
  PARSE VAR SUBRESULT SUBRC JESID
  IF JESID = '' THEN JESID = '-'

  IF SUBRC = 0 THEN DO
    CALL UPDATESTATE
    CALL OJSLOG RJNAME, 'RERUN', JESID, ,
                'OVERRIDE - QUEUED FOR' RCOUNT 'RUN(S)'
  END
  ELSE
    CALL OJSLOG RJNAME, 'RERUNFAIL', , SUBRC, ''

RETURN SUBRC JESID

/*================================================================= */
/* UPDATESTATE - OVERRIDE THE STATE ROW REGARDLESS OF ITS OLD VALUE */
/*================================================================= */
UPDATESTATE:
  ADDRESS TSO "ALLOC F(RRSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RRSDD (STEM RS. FINIS"

  REMAINING = RCOUNT - 1
  HIT = 0
  DO SX = 1 TO RS.0
    PARSE VAR RS.SX S_NAME .
    IF TRANSLATE(S_NAME) = RJNAME THEN DO
      RS.SX = RJNAME 'RUNNING 0 0' JESID DATE('S') NOWHHMM REMAINING,
              'DEMAND'
      HIT = 1
      LEAVE
    END
  END
  IF HIT = 0 THEN DO
    RS.0 = RS.0 + 1
    OJSIDX = RS.0
    RS.OJSIDX = RJNAME 'RUNNING 0 0' JESID DATE('S') NOWHHMM REMAINING,
              'DEMAND'
  END

  ADDRESS TSO "EXECIO" RS.0 "DISKW RRSDD (STEM RS. FINIS"
  ADDRESS TSO "FREE F(RRSDD)"
RETURN
./ ADD NAME=OJSRRTOP,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSRRTOP */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "rerun from top" equivalent - given a job that i */
/*            the root of a WAITFOR= dependency chain, override and */
/*            reset that job AND every job that depends on it */
/*            (directly or transitively) back to PENDING, then */
/*            resubmit the top job immediately. As each descendant */
/*            job later completes, OJSCHED's normal FIRECHILDREN */
/*            logic fires the next one, exactly as if the whole flo */
/*            were running fresh for the first time. */
/* */
/*            External function - called as: */
/*              OJSRRTOP(jobname) */
/* */
/* RETURNS  : "rc jesid"  for the top job's resubmission */
/*            rc = 8 if the job name was not found in the control */
/*            table at all. */
/*********************************************************************/

  ARG TOPNAME
  TOPNAME = TRANSLATE(STRIP(TOPNAME))

  /*-- read the whole control table: name/waitfor/dsn/member --*/
  ADDRESS TSO "ALLOC F(RTCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RTCDD (STEM RC. FINIS"
  ADDRESS TSO "FREE F(RTCDD)"

  CN = 0
  DO RX = 1 TO RC.0
    RLINE = STRIP(RC.RX)
    IF RLINE = '' | LEFT(RLINE,1) = '*' THEN ITERATE
    EQP = POS('=',RLINE)
    IF EQP = 0 THEN ITERATE
    RKEY = TRANSLATE(STRIP(SUBSTR(RLINE,1,EQP-1)))
    RVAL = STRIP(SUBSTR(RLINE,EQP+1))
    IF RKEY = 'JOB' THEN DO
      CN = CN + 1
      CNM.CN = TRANSLATE(RVAL)
      CWAIT.CN = ''
      CDSN.CN = ''
      CMEM.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF RKEY = 'WAITFOR' THEN CWAIT.CN = TRANSLATE(RVAL)
      IF RKEY = 'DSN'     THEN CDSN.CN  = RVAL
      IF RKEY = 'MEMBER'  THEN CMEM.CN  = TRANSLATE(RVAL)
    END
  END

  FOUNDJOB = 0
  DO CX = 1 TO CN
    IF CNM.CX = TOPNAME THEN FOUNDJOB = 1
  END
  IF FOUNDJOB = 0 THEN RETURN '8 '

  /*-- BFS over WAITFOR= edges to find every descendant of TOPNAME. */
  /*-- A job is a descendant if CURNAME is ANY ONE of its (possibly */
  /*-- comma-separated, multi-predecessor) WAITFOR= entries - reset */
  /*-- the whole chain doesn't require ALL of a job's predecessors */
  /*-- be in the reset set, just that at least one of them is. */
  VN = 1
  VISIT.1 = TOPNAME
  QHEAD = 1
  QTAIL = 1
  DO WHILE QHEAD <= QTAIL
    CURNAME = VISIT.QHEAD
    QHEAD = QHEAD + 1
    DO CX = 1 TO CN
      IF WORDPOS(CURNAME, TRANSLATE(CWAIT.CX,' ',',')) > 0 THEN DO
        ALREADY = 0
        DO VX = 1 TO VN
          IF VISIT.VX = CNM.CX THEN ALREADY = 1
        END
        IF ALREADY = 0 THEN DO
          VN = VN + 1
          VISIT.VN = CNM.CX
          QTAIL = QTAIL + 1
        END
      END
    END
  END

  /*-- reset (override) the state row for TOPNAME + every descendan */
  ADDRESS TSO "ALLOC F(RTSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RTSDD (STEM RS. FINIS"

  DO VX = 1 TO VN
    RNAME = VISIT.VX
    HIT = 0
    DO SX = 1 TO RS.0
      PARSE VAR RS.SX S_NAME .
      IF TRANSLATE(S_NAME) = RNAME THEN DO
        RS.SX = RNAME 'PENDING 0 0'
        HIT = 1
        LEAVE
      END
    END
    IF HIT = 0 THEN DO
      RS.0 = RS.0 + 1
      OJSIDX = RS.0
      RS.OJSIDX = RNAME 'PENDING 0 0'
    END
  END

  ADDRESS TSO "EXECIO" RS.0 "DISKW RTSDD (STEM RS. FINIS"
  ADDRESS TSO "FREE F(RTSDD)"

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  CALL OJSLOG TOPNAME, 'RRTOP', , ,
              'RESET' (VN-1) 'DESCENDANT JOB(S) TO PENDING'

  /*-- resubmit the top job now --*/
  TOPDSN = ''; TOPMEM = ''
  DO CX = 1 TO CN
    IF CNM.CX = TOPNAME THEN DO
      TOPDSN = CDSN.CX; TOPMEM = CMEM.CX
      LEAVE
    END
  END
  IF TOPDSN = '' THEN TOPDSN = 'USER.JCL'
  IF TOPMEM = '' THEN TOPMEM = TOPNAME

  SUBRESULT = OJSSUB(TOPNAME, TOPDSN, TOPMEM)
  PARSE VAR SUBRESULT SUBRC JESID
  IF JESID = '' THEN JESID = '-'

  ADDRESS TSO "ALLOC F(RTUDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RTUDD (STEM RU. FINIS"
  DO SX = 1 TO RU.0
    PARSE VAR RU.SX U_NAME .
    IF TRANSLATE(U_NAME) = TOPNAME THEN DO
      IF SUBRC = 0 THEN
        RU.SX = TOPNAME 'RUNNING 0 0' JESID DATE('S') NOWHHMM,
                '0 DEMAND'
      ELSE
        RU.SX = TOPNAME 'PENDING 0 0'
      LEAVE
    END
  END
  ADDRESS TSO "EXECIO" RU.0 "DISKW RTUDD (STEM RU. FINIS"
  ADDRESS TSO "FREE F(RTUDD)"

  IF SUBRC = 0 THEN
    CALL OJSLOG TOPNAME, 'SUBMIT', JESID, , '(RERUN FROM TOP)'
  ELSE
    CALL OJSLOG TOPNAME, 'RRTOPFAIL', , SUBRC, ''

RETURN SUBRC JESID
./ ADD NAME=OJSFORCE,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSFORCE */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "force complete" equivalent - mark a job COMPLET */
/*            with RC=0000 WITHOUT submitting or running any JCL, a */
/*            fire any job waiting on it (WAITFOR=). Operational us */
/*            case: the job actually ran outside the scheduler (e.g */
/*            manually, or on another system) and downstream work */
/*            needs to be released without re-executing it. */
/* */
/*            External function - called as: */
/*              OJSFORCE(jobname) */
/* */
/* RETURNS  : 0 always completes the force; the job name need not */
/*            already exist in OPENJES.STATE (a row is added). */
/*********************************************************************/

  ARG FJNAME
  FJNAME = TRANSLATE(STRIP(FJNAME))

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)

  /*-- force the state row to COMPLETE / RC=0000, no submission --*/
  ADDRESS TSO "ALLOC F(FCSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FCSDD (STEM FS. FINIS"

  HIT = 0
  DO SX = 1 TO FS.0
    PARSE VAR FS.SX S_NAME .
    IF TRANSLATE(S_NAME) = FJNAME THEN DO
      FS.SX = FJNAME 'COMPLETE 0 0000 FORCED' DATE('S') NOWHHMM,
              '0 DEMAND'
      HIT = 1
      LEAVE
    END
  END
  IF HIT = 0 THEN DO
    FS.0 = FS.0 + 1
    OJSIDX = FS.0
    FS.OJSIDX = FJNAME 'COMPLETE 0 0000 FORCED' DATE('S') NOWHHMM,
              '0 DEMAND'
  END

  ADDRESS TSO "EXECIO" FS.0 "DISKW FCSDD (STEM FS. FINIS"
  ADDRESS TSO "FREE F(FCSDD)"

  CALL OJSLOG FJNAME, 'FORCE', , '0000', 'NOT EXECUTED'

  /*-- fire any job whose WAITFOR= names this one, mirroring */
  /*-- OJSCHED's own FIRECHILDREN, kept self-contained per the */
  /*-- project's "small independent modules" rule */
  ADDRESS TSO "ALLOC F(FCCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FCCDD (STEM FC. FINIS"
  ADDRESS TSO "FREE F(FCCDD)"

  CN = 0
  DO CX = 1 TO FC.0
    CLINE = STRIP(FC.CX)
    IF CLINE = '' | LEFT(CLINE,1) = '*' THEN ITERATE
    EQP = POS('=',CLINE)
    IF EQP = 0 THEN ITERATE
    CKEY = TRANSLATE(STRIP(SUBSTR(CLINE,1,EQP-1)))
    CVAL = STRIP(SUBSTR(CLINE,EQP+1))
    IF CKEY = 'JOB' THEN DO
      CN = CN + 1
      CNM.CN = TRANSLATE(CVAL)
      CDSNX.CN = ''
      CMEMX.CN = ''
      CWAIT.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF CKEY = 'DSN'     THEN CDSNX.CN = CVAL
      IF CKEY = 'MEMBER'  THEN CMEMX.CN = TRANSLATE(CVAL)
      IF CKEY = 'WAITFOR' THEN CWAIT.CN = TRANSLATE(CVAL)
    END
  END

  DO CX = 1 TO CN
    IF WORDPOS(FJNAME, TRANSLATE(CWAIT.CX,' ',',')) > 0 THEN DO
      CHILDNAME = CNM.CX
      IF CHILDPENDING(CHILDNAME) THEN DO
        IF ALLREQDONE(CWAIT.CX) THEN DO
          CDSNU = CDSNX.CX;  IF CDSNU = '' THEN CDSNU = 'USER.JCL'
          CMEMU = CMEMX.CX;  IF CMEMU = '' THEN CMEMU = CHILDNAME
          SR = OJSSUB(CHILDNAME, CDSNU, CMEMU)
          PARSE VAR SR SRC SJID
          IF SJID = '' THEN SJID = '-'
          CALL OJSLOG CHILDNAME, 'SUBMIT', SJID, ,
                      '(TRIGGERED BY FORCE-COMPLETE OF' FJNAME')'
        END
      END
    END
  END

RETURN 0

/*================================================================= */
/* CHILDPENDING - TRUE IF A JOB HAS NOT ALREADY RUN (OR HAS NO ROW) */
/*================================================================= */
CHILDPENDING: PROCEDURE
  ARG CPNAME
  ADDRESS TSO "ALLOC F(FCPDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FCPDD (STEM FP. FINIS"
  ADDRESS TSO "FREE F(FCPDD)"
  DO PX = 1 TO FP.0
    PARSE VAR FP.PX P_NAME P_STATUS .
    IF TRANSLATE(P_NAME) = CPNAME THEN RETURN (P_STATUS = 'PENDING')
  END
RETURN 1

/*================================================================= */
/* ALLREQDONE - TRUE IF EVERY COMMA-SEPARATED JOB NAME IN WLIST SHO */
/*              STATUS=COMPLETE IN OPENJES.STATE. A child with */
/*              multiple predecessors only fires once ALL of them - */
/*              not just the one just force-completed - are done. */
/*================================================================= */
ALLREQDONE: PROCEDURE
  ARG WLIST
  ADDRESS TSO "ALLOC F(FCRDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FCRDD (STEM FR. FINIS"
  ADDRESS TSO "FREE F(FCRDD)"
  WLIST = TRANSLATE(WLIST,' ',',')
  DO WI = 1 TO WORDS(WLIST)
    WNAME = WORD(WLIST,WI)
    WSTAT = ''
    DO RX = 1 TO FR.0
      PARSE VAR FR.RX R_NAME R_STATUS .
      IF TRANSLATE(R_NAME) = WNAME THEN DO
        WSTAT = R_STATUS
        LEAVE
      END
    END
    IF WSTAT <> 'COMPLETE' THEN RETURN 0
  END
RETURN 1
./ ADD NAME=OJSLRLX,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSLRLX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Run-history / audit-log browse screen - CA-7's LRLOG */
/*            concept. Reads the structured OPENJES.HISTORY dataset */
/*            (written by OJSLOG alongside the flat OPENJES.LOG) an */
/*            displays it newest-event-first, with filtering. */
/* */
/*            Read-only by design - unlike the job monitor screen, */
/*            there is nothing to DO to a history line, only to loo */
/*            at it, so this exec has no line commands at all. */
/* */
/*            PRIMARY commands (typed on COMMAND ===>): */
/*              LH                  - show all history (clear filte */
/*              LH,JOB=jobname      - show only that job's events */
/*              LH,EVENT=code       - show only that event type */
/*              LH,DATE=yyyymmdd    - show only that date's events */
/*            (Exactly one filter attribute at a time, matching the */
/*            job monitor screen's LQ command - not combinable.) */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSLTBL'

  /*-- read the structured history, newest-first --*/
  ADDRESS TSO "ALLOC F(LRHDD) DSN(OPENJES.HISTORY) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR LRHDD (STEM LH. FINIS"
  ADDRESS TSO "FREE F(LRHDD)"

  ALLCNT = 0
  IF LH.0 > 0 THEN DO HX = LH.0 TO 1 BY -1
    HLINE = STRIP(LH.HX)
    IF HLINE = '' THEN ITERATE
    PARSE VAR HLINE H_DATE H_TIME H_JOB H_EVENT H_JESID H_RC H_DETAIL
    ALLCNT = ALLCNT + 1
    ALLDATE.ALLCNT   = H_DATE
    ALLTIME.ALLCNT   = H_TIME
    ALLJOB.ALLCNT    = TRANSLATE(H_JOB)
    ALLEVENT.ALLCNT  = TRANSLATE(H_EVENT)
    ALLJESID.ALLCNT  = H_JESID
    ALLRC.ALLCNT     = H_RC
    ALLDETAIL.ALLCNT = H_DETAIL
  END

  FILTMODE = ''
  FILTVAL  = ''
  FILTMSG  = 'ALL HISTORY ('ALLCNT 'EVENTS)'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDTABLE

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSLRLP)"
    LXRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF LXRC > 4 THEN LEAVE            /* PF3/END                     */

    IF CMD = 'LH' | LEFT(CMD,3) = 'LH,' | LEFT(CMD,3) = 'LH ' THEN
      CALL HANDLELH CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* BUILDTABLE - (RE)CREATE OJSLTBL FROM THE ALL* ARRAYS, APPLYING T */
/*              CURRENT FILTMODE/FILTVAL */
/*================================================================= */
BUILDTABLE:
  "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL

  ADDRESS ISPEXEC "TBCREATE" TBL "NAMES(JDATE JTIME JOBNAME JEVENT,
      JJESID JRC JDETAIL) NOWRITE"

  DO AX = 1 TO ALLCNT
    MATCH = 1
    IF FILTMODE = 'JOB' THEN
      MATCH = (ALLJOB.AX = FILTVAL)
    ELSE IF FILTMODE = 'EVENT' THEN
      MATCH = (ALLEVENT.AX = FILTVAL)
    ELSE IF FILTMODE = 'DATE' THEN
      MATCH = (ALLDATE.AX = FILTVAL)

    IF MATCH THEN DO
      JDATE   = ALLDATE.AX
      JTIME   = ALLTIME.AX
      JOBNAME = ALLJOB.AX
      JEVENT  = ALLEVENT.AX
      JJESID  = ALLJESID.AX
      JRC     = ALLRC.AX
      JDETAIL = ALLDETAIL.AX
      ADDRESS ISPEXEC "TBADD" TBL
    END
  END
RETURN

/*================================================================= */
/* HANDLELH - PARSE AND APPLY AN "LH" PRIMARY COMMAND */
/*================================================================= */
HANDLELH:
  PARSE ARG LHCMD
  LHCMD2 = TRANSLATE(LHCMD, ' ', ',')
  PARSE VAR LHCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL = '' THEN DO
    FILTMODE = ''; FILTVAL = ''
    FILTMSG = 'ALL HISTORY ('ALLCNT 'EVENTS)'
  END
  ELSE IF LEFT(QUAL,4) = 'JOB=' THEN DO
    FILTVAL = SUBSTR(QUAL,5)
    FILTMODE = 'JOB'; FILTMSG = 'JOB='FILTVAL
  END
  ELSE IF LEFT(QUAL,6) = 'EVENT=' THEN DO
    FILTVAL = SUBSTR(QUAL,7)
    FILTMODE = 'EVENT'; FILTMSG = 'EVENT='FILTVAL
  END
  ELSE IF LEFT(QUAL,5) = 'DATE=' THEN DO
    FILTVAL = SUBSTR(QUAL,6)
    FILTMODE = 'DATE'; FILTMSG = 'DATE='FILTVAL
  END
  ELSE DO
    FILTMODE = 'JOB'; FILTVAL = QUAL; FILTMSG = 'JOB='FILTVAL
  END

  CALL BUILDTABLE
RETURN
./ ADD NAME=OJSFLOWX,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSFLOWX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job Flow structure view - visualizes the hierarchical */
/*            predecessor/successor job flow as an indented tree, */
/*            reading only from OPENJES.CONTROL/OPENJES.STATE (same */
/*            data every other screen already uses). This subsumes */
/*            two roadmap items at once: a "reverse RQMTS" (who */
/*            depends on me, not just what am I waiting on) and an */
/*            on-demand job-flow diagram. */
/* */
/*            Read-only, like the run-history screen - there's */
/*            nothing to DO to a flow line, only look at it. */
/* */
/*            PRIMARY commands (typed on COMMAND ===>): */
/*              FLOW               - show every root's full tree */
/*              FLOW,JOB=jobname   - show only the connected chain */
/*                                   containing that job (every */
/*                                   ancestor root it traces back t */
/*                                   down through every descendant) */
/*                                   with that job marked >>> */
/* */
/*            A job with multiple predecessors (see lesson 2's */
/*            MERGE01 example) is rendered once under EACH parent - */
/*            for the small job counts this project ships with, tha */
/*            redundancy is more legible than a shared-node graph */
/*            layout would be worth building. Each occurrence shows */
/*            a "(REQUIRES ALL: ...)" annotation listing every */
/*            predecessor, so the multi-parent relationship is neve */
/*            ambiguous regardless of which branch you're reading i */
/*            from. */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSFTBL'

  /*-- read control table: job name, job-only predecessors (WAITFOR */
  /*-- dataset/time triggers (for root annotations), and everything */
  /*-- OJSCYC needs for classification */
  ADDRESS TSO "ALLOC F(FLCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FLCDD (STEM FC. FINIS"
  ADDRESS TSO "FREE F(FLCDD)"

  CN = 0
  DO FX = 1 TO FC.0
    FLINE_IN = STRIP(FC.FX)
    IF FLINE_IN = '' | LEFT(FLINE_IN,1) = '*' THEN ITERATE
    EQP = POS('=',FLINE_IN)
    IF EQP = 0 THEN ITERATE
    FKEY = TRANSLATE(STRIP(SUBSTR(FLINE_IN,1,EQP-1)))
    FVAL = STRIP(SUBSTR(FLINE_IN,EQP+1))
    IF FKEY = 'JOB' THEN DO
      CN = CN + 1
      CNAME.CN = TRANSLATE(FVAL)
      CPRED.CN = ''; CWAITDSV.CN = ''; CTIMEV.CN = ''; CCYCLEV.CN = ''
      CDAYSV.CN = ''; CDOMV.CN = ''; CMONTHSV.CN = ''; CDATESV.CN = ''
      CFREQV.CN = ''; CCTLST.CN = 'ACTIVE'
      CANYV.CN = ''; CDUEV.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF FKEY = 'WAITFOR'   THEN CPRED.CN    = TRANSLATE(FVAL)
      IF FKEY = 'WAITFORDS' THEN CWAITDSV.CN = FVAL
      IF FKEY = 'WAITFORANY' THEN CANYV.CN   = TRANSLATE(FVAL)
      IF FKEY = 'DUEOUT'    THEN CDUEV.CN    = FVAL
      IF FKEY = 'TIME'      THEN CTIMEV.CN   = FVAL
      IF FKEY = 'CYCLE'     THEN CCYCLEV.CN  = TRANSLATE(FVAL)
      IF FKEY = 'DAYS'      THEN CDAYSV.CN   = TRANSLATE(FVAL)
      IF FKEY = 'DOM'       THEN CDOMV.CN    = TRANSLATE(FVAL)
      IF FKEY = 'MONTHS'    THEN CMONTHSV.CN = TRANSLATE(FVAL)
      IF FKEY = 'DATES'     THEN CDATESV.CN  = FVAL
      IF FKEY = 'FREQ'      THEN CFREQV.CN   = TRANSLATE(FVAL)
      IF FKEY = 'STATUS'    THEN CCTLST.CN   = TRANSLATE(FVAL)
    END
  END

  /*-- normalize legacy FREQ=/DAYS=-without-CYCLE=, same as elsewhe */
  DO CX = 1 TO CN
    IF CCYCLEV.CX = '' THEN DO
      IF CFREQV.CX = 'DAILY' THEN CCYCLEV.CX = 'DAILY'
      ELSE IF CFREQV.CX = 'MONTHEND' THEN DO
        CCYCLEV.CX = 'MONTHLY'
        CDOMV.CX   = 'LAST'
      END
      ELSE IF CDAYSV.CX <> '' THEN CCYCLEV.CX = 'WEEKLY'
    END
  END

  /*-- read state table: run status per job (default PENDING if thi */
  /*-- job has never been through an OJSCHED cycle yet) */
  ADDRESS TSO "ALLOC F(FLSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FLSDD (STEM FS. FINIS"
  ADDRESS TSO "FREE F(FLSDD)"

  SN = 0
  DO FX = 1 TO FS.0
    SLINE = STRIP(FS.FX)
    IF SLINE = '' THEN ITERATE
    SN = SN + 1
    PARSE VAR SLINE SNAME.SN SRUNST.SN .
  END

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  /* SSCN WINDOW, MINUTES - MUST MATCH OJSMONX SO   */
  LOOKAHEAD = 60
                      /* BOTH SCREENS AGREE ON WHAT COUNTS AS "SOON */

  /*-- classify every job into the same CA-7 queue codes the monito */
  /*-- screen uses, ANDing whichever of TIME/WAITFORDS/WAITFOR appl */
  /*-- ORing WAITFORANY= if present, with the same SCAN (scheduled- */
  /*-- scan lookahead) and LATE (due-out overdue) tiers OJSMONX has */
  DO CX = 1 TO CN
    RUNST = 'PENDING'
    DO SX = 1 TO SN
      IF SNAME.SX = CNAME.CX THEN DO
        RUNST = SRUNST.SX
        LEAVE
      END
    END

    IF CCTLST.CX = 'HELD' THEN QUEUE.CX = 'HLD'
    ELSE IF CCTLST.CX = 'CANCELLED' THEN QUEUE.CX = 'CNCL'
    ELSE IF RUNST = 'RUNNING' THEN QUEUE.CX = 'ACT'
    ELSE IF RUNST = 'COMPLETE' THEN QUEUE.CX = 'DONE'
    ELSE IF RUNST = 'FAILED' THEN QUEUE.CX = 'FAIL'
    ELSE DO
      TIMEOK = 1; TIMENOTYET = 0; MINSAWAY = -1
      DSOK = 1; JOBOK = 1

      IF CTIMEV.CX <> '' THEN DO
        IF OJSCYC(CCYCLEV.CX, CDAYSV.CX, CDOMV.CX, CMONTHSV.CX,,
                  CDATESV.CX) = 0 THEN TIMEOK = 0
        ELSE IF NOWHHMM < CTIMEV.CX THEN DO
          TIMEOK = 0
          TIMENOTYET = 1
          NOWMIN = SUBSTR(NOWHHMM,1,2)*60 + SUBSTR(NOWHHMM,3,2)
          TRGMIN = SUBSTR(CTIMEV.CX,1,2)*60 + SUBSTR(CTIMEV.CX,3,2)
          MINSAWAY = TRGMIN - NOWMIN
        END
      END

      IF CWAITDSV.CX <> '' THEN DO
        CDSLIST = TRANSLATE(CWAITDSV.CX,' ',',')
        DO DI = 1 TO WORDS(CDSLIST)
          IF SYSDSN(WORD(CDSLIST,DI)) <> 'OK' THEN DSOK = 0
        END
      END

      IF CPRED.CX <> '' THEN DO
        CWLIST = TRANSLATE(CPRED.CX,' ',',')
        DO WI = 1 TO WORDS(CWLIST)
          WNAME = WORD(CWLIST,WI)
          PREDST = 'PENDING'
          DO SX = 1 TO SN
            IF SNAME.SX = WNAME THEN DO
              PREDST = SRUNST.SX
              LEAVE
            END
          END
          IF PREDST <> 'COMPLETE' THEN JOBOK = 0
        END
      END

      ANYOK = 1
      IF CANYV.CX <> '' THEN DO
        ANYLIST = TRANSLATE(CANYV.CX,' ',',')
        ANYHIT = 0
        DO WI = 1 TO WORDS(ANYLIST)
          WNAME = WORD(ANYLIST,WI)
          PREDST = 'PENDING'
          DO SX = 1 TO SN
            IF SNAME.SX = WNAME THEN DO
              PREDST = SRUNST.SX
              LEAVE
            END
          END
          IF PREDST = 'COMPLETE' THEN ANYHIT = 1
        END
        ANYOK = ANYHIT
      END

      IF TIMEOK & DSOK & JOBOK & ANYOK THEN QUEUE.CX = 'RDY'
      ELSE IF DSOK & JOBOK & ANYOK & TIMENOTYET & MINSAWAY >= 0,
              & MINSAWAY <= LOOKAHEAD THEN QUEUE.CX = 'SCAN'
      ELSE QUEUE.CX = 'REQ'
    END

    IF CDUEV.CX <> '' THEN DO
      IF (QUEUE.CX = 'ACT' | QUEUE.CX = 'REQ' | QUEUE.CX = 'RDY',
         |QUEUE.CX='SCAN')&NOWHHMM>CDUEV.CX THEN QUEUE.CX='LATE'
    END
  END

  FILTMODE = ''
  FILTVAL  = ''
  FILTMSG  = 'EVERY ROOT (FULL FOREST)'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDTREE

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSFLOWP)"
    FXRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF FXRC > 4 THEN LEAVE            /* PF3/END                     */

    IF CMD = 'FLOW' | LEFT(CMD,5) = 'FLOW,' |,
      LEFT(CMD,5) = 'FLOW ' THEN
      CALL HANDLEFLOW CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* HANDLEFLOW - PARSE AND APPLY A "FLOW" PRIMARY COMMAND */
/*================================================================= */
HANDLEFLOW:
  PARSE ARG FLCMD
  FLCMD2 = TRANSLATE(FLCMD, ' ', ',')
  PARSE VAR FLCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL = '' THEN DO
    FILTMODE = ''; FILTVAL = ''; FILTMSG = 'EVERY ROOT (FULL FOREST)'
  END
  ELSE DO
    IF LEFT(QUAL,4) = 'JOB=' THEN FILTVAL = SUBSTR(QUAL,5)
    ELSE FILTVAL = QUAL
    FILTMODE = 'JOB'; FILTMSG = 'CHAIN CONTAINING JOB='FILTVAL
  END

  CALL BUILDTREE
RETURN

/*================================================================= */
/* BUILDTREE - (RE)CREATE OJSFTBL FROM THE PARSED CONTROL TABLE, */
/*             HONORING THE CURRENT FILTMODE/FILTVAL */
/*================================================================= */
BUILDTREE:
  "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL
  ADDRESS ISPEXEC "TBCREATE" TBL "NAMES(FLINE) NOWRITE"

  FLINECNT = 0

  IF FILTMODE = 'JOB' THEN DO
    CALL FINDRELEVANTROOTS FILTVAL
    DO RX = 1 TO RELROOTCNT
      CALL RENDERNODE RELROOT.RX, 0
    END
    IF RELROOTCNT = 0 THEN DO
      FLINECNT = 1
      FLINE.1 = 'JOB "'FILTVAL'" NOT FOUND IN OPENJES.CONTROL.'
    END
  END
  ELSE DO CX = 1 TO CN
    IF CPRED.CX = '' & CANYV.CX = '' THEN CALL RENDERNODE CX, 0
  END

  DO FX = 1 TO FLINECNT
    FLINE = FLINE.FX
    ADDRESS ISPEXEC "TBADD" TBL
  END
RETURN

/*================================================================= */
/* RENDERNODE - RECURSIVELY RENDER ONE NODE AND ALL ITS SUCCESSORS, */
/*              INDENTED ONE LEVEL DEEPER EACH TIME. A JOB WITH */
/*              MULTIPLE PREDECESSORS IS RENDERED ONCE UNDER EACH O */
/*              (SEE MODULE HEADER) - A DEPTH CAP GUARDS AGAINST A */
/*              CONTROL-TABLE CYCLE (JOB A WAITING ON JOB B WAITING */
/*              JOB A) TURNING INTO INFINITE RECURSION. */
/*================================================================= */
RENDERNODE: PROCEDURE EXPOSE CNAME. CPRED. CWAITDSV. CTIMEV. CANYV.,
                              CDUEV. QUEUE. CN FLINE. FLINECNT FILTVAL,
                              FILTMODE
  ARG NODEIX, DEPTH

  IF DEPTH > 20 THEN DO
    FLINECNT = FLINECNT + 1
    FLINE.FLINECNT = COPIES('  ',DEPTH)'... (DEPTH LIMIT - POSSIBLE',
                     'CONTROL-TABLE CYCLE)'
    RETURN
  END

  INDENT = COPIES('  ', DEPTH)
  CONNECTOR = ''
  IF DEPTH > 0 THEN CONNECTOR = '+-> '

  MARK = ''
  IF FILTMODE = 'JOB' & CNAME.NODEIX = FILTVAL THEN MARK = '>>> '

  ANNOT = ''
  IF CPRED.NODEIX = '' & CANYV.NODEIX = '' THEN DO
    IF CTIMEV.NODEIX <> '' THEN ANNOT = ANNOT '(TIME='CTIMEV.NODEIX')'
  END
  IF CWAITDSV.NODEIX <> '' THEN
    ANNOT = ANNOT '(DATASET:' CWAITDSV.NODEIX')'
  IF CPRED.NODEIX = '' & CTIMEV.NODEIX = '' & CWAITDSV.NODEIX = '',
     & CANYV.NODEIX = '' THEN,
     ANNOT = '(TYPE=RUN - DEMAND/RERUN/FORCE ONLY)'
  IF WORDS(TRANSLATE(CPRED.NODEIX,' ',',')) > 1 THEN
    ANNOT = ANNOT '(REQUIRES ALL:' CPRED.NODEIX')'
  IF CANYV.NODEIX <> '' THEN
    ANNOT = ANNOT '(REQUIRES ANY:' CANYV.NODEIX')'
  IF CDUEV.NODEIX <> '' THEN
    ANNOT = ANNOT '(DUE:'CDUEV.NODEIX')'

  NAMEPART = INDENT || CONNECTOR || MARK || CNAME.NODEIX
  IF LENGTH(NAMEPART) < 34 THEN NAMEPART = LEFT(NAMEPART,34)
  LINE = NAMEPART '['||QUEUE.NODEIX||']'
  IF ANNOT <> '' THEN LINE = LINE STRIP(ANNOT)

  FLINECNT = FLINECNT + 1
  FLINE.FLINECNT = LINE

  DO CX = 1 TO CN
    ISCHILD = (WORDPOS(CNAME.NODEIX, TRANSLATE(CPRED.CX,' ',',')) > 0),
            | (WORDPOS(CNAME.NODEIX, TRANSLATE(CANYV.CX,' ',',')) > 0)
    IF ISCHILD THEN CALL RENDERNODE CX, DEPTH+1
  END
RETURN

/*================================================================= */
/* FINDRELEVANTROOTS - WALK BACKWARD FROM STARTNAME THROUGH WAITFOR */
/*                     PREDECESSORS UNTIL EVERY TRUE ROOT (NO JOB */
/*                     PREDECESSOR OF ITS OWN) IS FOUND - HANDLES A */
/*                     MULTI-PREDECESSOR JOB CORRECTLY, SINCE IT MA */
/*                     TRACE BACK TO MORE THAN ONE ROOT. */
/*================================================================= */
FINDRELEVANTROOTS: PROCEDURE EXPOSE CNAME. CPRED. CANYV. CN RELROOT.,
                                     RELROOTCNT
  ARG STARTNAME
  RELROOTCNT = 0

  FOUNDSTART = 0
  DO CX = 1 TO CN
    IF CNAME.CX = STARTNAME THEN FOUNDSTART = 1
  END
  IF FOUNDSTART = 0 THEN RETURN

  VISN = 1; VIS.1 = STARTNAME
  QH = 1; QT = 1; Q.1 = STARTNAME

  DO WHILE QH <= QT
    CUR = Q.QH
    QH = QH + 1

    CURIX = 0
    DO CX = 1 TO CN
      IF CNAME.CX = CUR THEN DO
        CURIX = CX
        LEAVE
      END
    END
    IF CURIX = 0 THEN ITERATE

    IF CPRED.CURIX = '' & CANYV.CURIX = '' THEN DO
      ALREADY = 0
      DO RX = 1 TO RELROOTCNT
        IF RELROOT.RX = CURIX THEN ALREADY = 1
      END
      IF ALREADY = 0 THEN DO
        RELROOTCNT = RELROOTCNT + 1
        RELROOT.RELROOTCNT = CURIX
      END
    END
    ELSE DO
      /*-- combine both WAITFOR= (AND) and WAITFORANY= (OR) lists - */
      /*-- either kind of link means CUR traces back through it */
      PLIST = TRANSLATE(CPRED.CURIX,' ',',') TRANSLATE(CANYV.CURIX,,
              ' ',',')
      DO PI = 1 TO WORDS(PLIST)
        PN = WORD(PLIST,PI)
        ALREADYVIS = 0
        DO VX = 1 TO VISN
          IF VIS.VX = PN THEN ALREADYVIS = 1
        END
        IF ALREADYVIS = 0 THEN DO
          VISN = VISN + 1
          VIS.VISN = PN
          QT = QT + 1
          Q.QT = PN
        END
      END
    END
  END
RETURN
./ ADD NAME=OJSDOCX,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSDOCX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job Documentation screen - real CA-7's own concept */
/*            (its DB.3-style documentation database: free-text */
/*            recovery notes, contacts, and special handling */
/*            instructions attached to a job) - see */
/*            doc/CA7-FIDELITY.md for how this compares to the real */
/*            thing. */
/* */
/*            Prompts for a job name (reusing OJSPRM), shows its up */
/*            to 8 lines of existing documentation (blank if none), */
/*            lets you edit them, and on save SURGICALLY splices ju */
/*            that job's DOC= lines back into OPENJES.CONTROL - */
/*            deliberately not a full-table rewrite like OJSJOBED's */
/*            own save, since this screen's whole job is touching */
/*            ONE job's notes without risking anything else in a */
/*            control table that may have been edited by someone */
/*            else in the meantime. */
/*********************************************************************/

  ADDRESS ISPEXEC

  DO FOREVER
    ZPRMJOB = '(NEW LOOKUP)'
    ZPRMTXT = 'ENTER JOB NAME TO VIEW/EDIT ITS DOCUMENTATION'
    ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
    /* PF3/END - EXIT THE SCREEN   */
    IF RC > 0 THEN LEAVE
    DOCJOB = TRANSLATE(STRIP(PRMVAL))
    IF DOCJOB = '' THEN ITERATE

    CALL LOADDOC DOCJOB
    ZDOCJOB = DOCJOB

    ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
    ADDRESS ISPEXEC "DISPLAY PANEL(OJSDOCP)"
    DPRC = RC
    ADDRESS ISPEXEC "LIBDEF ISPPLIB"

    IF DPRC = 0 THEN CALL SAVEDOC DOCJOB
  END

EXIT 0

/*================================================================= */
/* LOADDOC - READ OPENJES.CONTROL, FIND DOCJOB'S EXISTING DOC= LINE */
/*           (IF ANY), POPULATE DOCL1-DOCL8 FOR THE PANEL */
/*================================================================= */
LOADDOC:
  PARSE ARG LDJOB
  DOCL1=''; DOCL2=''; DOCL3=''; DOCL4=''; DOCL5=''
  DOCL6=''; DOCL7=''; DOCL8=''

  ADDRESS TSO "ALLOC F(DOCRDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR DOCRDD (STEM DC. FINIS"
  ADDRESS TSO "FREE F(DOCRDD)"

  INBLOCK = 0; FOUND = 0; DN = 0
  DO DX = 1 TO DC.0
    DLINE = STRIP(DC.DX)
    IF DLINE = '' THEN ITERATE
    EQP = POS('=',DLINE)
    IF EQP = 0 THEN ITERATE
    DKEY = TRANSLATE(STRIP(SUBSTR(DLINE,1,EQP-1)))
    DVAL = STRIP(SUBSTR(DLINE,EQP+1))
    IF DKEY = 'JOB' THEN DO
      /* PAST OUR JOB'S BLOCK - DONE   */
      IF FOUND THEN LEAVE
      INBLOCK = (TRANSLATE(DVAL) = LDJOB)
      IF INBLOCK THEN FOUND = 1
    END
    ELSE IF INBLOCK & DKEY = 'DOC' & DN < 8 THEN DO
      DN = DN + 1
      IF DN = 1 THEN DOCL1 = DVAL
      IF DN = 2 THEN DOCL2 = DVAL
      IF DN = 3 THEN DOCL3 = DVAL
      IF DN = 4 THEN DOCL4 = DVAL
      IF DN = 5 THEN DOCL5 = DVAL
      IF DN = 6 THEN DOCL6 = DVAL
      IF DN = 7 THEN DOCL7 = DVAL
      IF DN = 8 THEN DOCL8 = DVAL
    END
  END
RETURN

/*================================================================= */
/* SAVEDOC - SURGICALLY SPLICE DOCJOB'S DOC= LINES BACK INTO */
/*           OPENJES.CONTROL, LEAVING EVERYTHING ELSE UNTOUCHED. */
/*           INSERTS THE NEW LINES RIGHT BEFORE THE BLOCK'S OWN */
/*           TRAILING "*" SEPARATOR IF ONE EXISTS, ELSE AT THE END */
/*           THE BLOCK - MATCHING WHERE OJSJOBED ITSELF PLACES THEM */
/*================================================================= */
SAVEDOC:
  PARSE ARG SVJOB

  ADDRESS TSO "ALLOC F(DOCWDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR DOCWDD (STEM SC. FINIS"

  /*-- find the target job's block: START (its JOB= line) and END */
  /*-- (the line just before the next JOB=, or end of file) */
  START = 0; ENDX = SC.0
  DO SX = 1 TO SC.0
    SLINE = STRIP(SC.SX)
    EQP = POS('=',SLINE)
    IF EQP = 0 THEN ITERATE
    SKEY = TRANSLATE(STRIP(SUBSTR(SLINE,1,EQP-1)))
    IF SKEY = 'JOB' THEN DO
      SVAL = TRANSLATE(STRIP(SUBSTR(SLINE,EQP+1)))
      IF START = 0 & SVAL = SVJOB THEN START = SX
      ELSE IF START > 0 & SX > START THEN DO
        ENDX = SX - 1
        LEAVE
      END
    END
  END

  IF START = 0 THEN DO
    /*-- job not found (renamed/deleted since LOADDOC?) - nothing */
    /*-- safe to splice into, so do nothing rather than guess wrong */
    ADDRESS TSO "FREE F(DOCWDD)"
    RETURN
  END

  /*-- within [START..ENDX], keep every non-DOC line; find the */
  /*-- insertion point (before a trailing pure "*" separator, if an */
  KN = 0
  DO SX = START TO ENDX
    SLINE = STRIP(SC.SX)
    EQP = POS('=',SLINE)
    ISDOC = 0
    IF EQP > 0 THEN DO
      IF TRANSLATE(STRIP(SUBSTR(SLINE,1,EQP-1))) = 'DOC' THEN ISDOC = 1
    END
    IF ISDOC = 0 THEN DO
      KN = KN + 1
      KEEP.KN = SC.SX
    END
  END

  /* DEFAULT: AFTER EVERYTHING     */
  INSPOS = KN + 1
  IF KN > 0 THEN DO
    IF STRIP(KEEP.KN) = '*' THEN INSPOS = KN
  END

  /*-- build the replacement block: KEEP lines with new DOC= lines */
  /*-- spliced in at INSPOS */
  NEWN = 0
  DO KX = 1 TO KN
    IF KX = INSPOS THEN CALL ADDNEWDOCS
    NEWN = NEWN + 1
    NEWBLK.NEWN = KEEP.KX
  END
  IF INSPOS > KN THEN CALL ADDNEWDOCS

  /*-- reassemble the whole file: before START, the new block, afte */
  /*-- ENDX */
  OUT.0 = 0
  DO SX = 1 TO START - 1
    OUT.0 = OUT.0 + 1; OJSIDX = OUT.0;  OUT.OJSIDX = SC.SX
  END
  DO NX = 1 TO NEWN
    OUT.0 = OUT.0 + 1; OJSIDX = OUT.0;  OUT.OJSIDX = NEWBLK.NX
  END
  DO SX = ENDX + 1 TO SC.0
    OUT.0 = OUT.0 + 1; OJSIDX = OUT.0;  OUT.OJSIDX = SC.SX
  END

  ADDRESS TSO "EXECIO" OUT.0 "DISKW DOCWDD (STEM OUT. FINIS"
  ADDRESS TSO "FREE F(DOCWDD)"

  CALL OJSLOG SVJOB, 'DOCSAVE', , , 'JOB DOCUMENTATION UPDATED'
RETURN

/*================================================================= */
/* ADDNEWDOCS - APPEND THE NEW DOCL1-DOCL8 (SKIPPING BLANKS) TO */
/*              NEWBLK. - LOCAL HELPER FOR SAVEDOC, SHARES ITS */
/*              VARIABLES SINCE THIS EXEC USES NO PROCEDURE ISOLATI */
/*================================================================= */
ADDNEWDOCS:
  IF DOCL1 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL1; END
  IF DOCL2 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL2; END
  IF DOCL3 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL3; END
  IF DOCL4 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL4; END
  IF DOCL5 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL5; END
  IF DOCL6 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL6; END
  IF DOCL7 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL7; END
  IF DOCL8 <> '' THEN DO; NEWN=NEWN+1; NEWBLK.NEWN='DOC='DOCL8; END
RETURN
./ ADD NAME=OJSFRCX,LIST=ALL
/* REXX */
/*********************************************************************/
/* MODULE   : OJSFRCX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Forecast - a real, confirmed CA-7 feature (see */
/*            doc/CA7-FIDELITY.md): a multi-day-ahead report of wha */
/*            will run and when, for capacity planning. Distinct */
/*            from SSCN/SCAN's short lookahead window - this looks */
/*            days ahead, not minutes, and covers every AUTO job's */
/*            whole calendar window rather than just what's imminen */
/* */
/*            Read-only, like the run-history and job-flow screens */
/*            there's nothing to DO to a forecast line, only look a */
/*            it. */
/* */
/*            Reuses OJSCYC/OJSCAL's OWN cycle-matching logic again */
/*            an EXPLICIT future date (both were extended with an */
/*            optional sixth/second ASOF parameter for exactly this */
/*            rather than this screen carrying yet another independ */
/*            reimplementation of calendar matching).               */
/* */
/*            PRIMARY commands (typed on COMMAND ===>):              */
/*              FRC             - forecast the default 7-day window */
/*              FRC,DAYS=n      - forecast n days ahead instead (1- */
/* */
/*            Only jobs with a CYCLE= and/or TIME= are forecastable */
/*            at all - a job triggered purely by WAITFOR=/ */
/*            WAITFORANY=/WAITFORDS=, with neither, has no calendar */
/*            basis to project forward from. A forecastable job tha */
/*            ALSO carries one of those conditions still shows up */
/*            (the calendar portion is real information), annotated */
/*            to make clear the calendar match alone doesn't */
/*            guarantee it actually fires that day. */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSRTBL'

  ADDRESS TSO "ALLOC F(FRCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FRCDD (STEM FRC. FINIS"
  ADDRESS TSO "FREE F(FRCDD)"

  CN = 0
  DO FX = 1 TO FRC.0
    FLINE = STRIP(FRC.FX)
    IF FLINE = '' | LEFT(FLINE,1) = '*' THEN ITERATE
    EQP = POS('=',FLINE)
    IF EQP = 0 THEN ITERATE
    FKEY = TRANSLATE(STRIP(SUBSTR(FLINE,1,EQP-1)))
    FVAL = STRIP(SUBSTR(FLINE,EQP+1))
    IF FKEY = 'JOB' THEN DO
      CN = CN + 1
      CNAME.CN = TRANSLATE(FVAL)
      CTIME.CN = ''; CCYCLE.CN = ''; CDAYS.CN = ''; CDOM.CN = ''
      CMONTHS.CN = ''; CDATES.CN = ''; CWAIT.CN = ''; CWAITANY.CN = ''
      CWAITDS.CN = ''; CCTLST.CN = 'ACTIVE'
    END
    ELSE IF CN > 0 THEN DO
      IF FKEY = 'TIME'      THEN CTIME.CN    = FVAL
      IF FKEY = 'CYCLE'     THEN CCYCLE.CN   = TRANSLATE(FVAL)
      IF FKEY = 'DAYS'      THEN CDAYS.CN    = TRANSLATE(FVAL)
      IF FKEY = 'DOM'       THEN CDOM.CN     = TRANSLATE(FVAL)
      IF FKEY = 'MONTHS'    THEN CMONTHS.CN  = TRANSLATE(FVAL)
      IF FKEY = 'DATES'     THEN CDATES.CN   = FVAL
      IF FKEY = 'WAITFOR'   THEN CWAIT.CN    = TRANSLATE(FVAL)
      IF FKEY = 'WAITFORANY' THEN CWAITANY.CN = TRANSLATE(FVAL)
      IF FKEY = 'WAITFORDS' THEN CWAITDS.CN  = FVAL
      IF FKEY = 'STATUS'    THEN CCTLST.CN   = TRANSLATE(FVAL)
    END
  END

  DAYSAHEAD = 7
  FILTMSG = 'NEXT' DAYSAHEAD 'DAYS'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDFORECAST

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSFRCP)"
    FRRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF FRRC > 4 THEN LEAVE            /* PF3/END                     */

    IF CMD = 'FRC' | LEFT(CMD,4) = 'FRC,' | LEFT(CMD,4) = 'FRC ' THEN
      CALL HANDLEFRC CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* HANDLEFRC - PARSE AND APPLY AN "FRC" PRIMARY COMMAND */
/*================================================================= */
HANDLEFRC:
  PARSE ARG FRCMD
  FRCMD2 = TRANSLATE(FRCMD, ' ', ',')
  PARSE VAR FRCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL <> '' & LEFT(QUAL,5) = 'DAYS=' THEN DO
    REQDAYS = STRIP(SUBSTR(QUAL,6))
    IF DATATYPE(REQDAYS,'W') & REQDAYS > 0 & REQDAYS <= 31 THEN
      DAYSAHEAD = REQDAYS
  END

  FILTMSG = 'NEXT' DAYSAHEAD 'DAYS'
  CALL BUILDFORECAST
RETURN

/*================================================================= */
/* BUILDFORECAST - (RE)CREATE OJSRTBL, PROJECTING EVERY FORECASTABL */
/*   JOB'S OJSCYC/OJSCAL ELIGIBILITY FORWARD OVER DAYSAHEAD DAYS, */
/*   TODAY (DAY 0) THROUGH DAYSAHEAD-1 DAYS OUT. WITHIN EACH DATE, */
/*   ROWS ARE INSERTION-SORTED BY TIME (BLANK-TIME JOBS LAST) SINCE */
/*   THE JOB COUNT IS SMALL ENOUGH THAT A SIMPLE SORT IS PLENTY. */
/*================================================================= */
BUILDFORECAST:
  ADDRESS ISPEXEC "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL
  ADDRESS ISPEXEC "TBCREATE" TBL "NAMES(FDATE FDOW FJOB FTIME FNOTE)",
                  "NOWRITE"

  TODAYBASE = DATE('B')

  DO DX = 0 TO DAYSAHEAD - 1
    CANDATE = DATE('S', TODAYBASE + DX, 'B')
    CANDOW  = OJSCAL('DOW', CANDATE)

    RN = 0
    DO CX = 1 TO CN
      IF CCTLST.CX = 'CANCELLED' THEN ITERATE
      /* not forecastable */
      IF CCYCLE.CX = '' & CTIME.CX = '' THEN ITERATE

      ELIGIBLE = OJSCYC(CCYCLE.CX, CDAYS.CX, CDOM.CX, CMONTHS.CX,,
                        CDATES.CX, CANDATE)
      IF ELIGIBLE = 0 THEN ITERATE

      NOTE = ''
      IF CCTLST.CX = 'HELD' THEN NOTE = '(CURRENTLY HELD)'
      IF CWAIT.CX <> '' | CWAITANY.CX <> '' | CWAITDS.CX <> '' THEN DO
        IF NOTE <> '' THEN NOTE = NOTE' '
        NOTE = NOTE'(ALSO REQUIRES CONDITIONS - SEE RQMTS)'
      END

      /*-- insertion point: keep this date's rows time-ordered, bla */
      /*-- times last, without needing a general-purpose sort routi */
      INSPOS = RN + 1
      DO IX = 1 TO RN
        THISKEY = CTIME.CX;  IF THISKEY = '' THEN THISKEY = '9999'
        OTHERKEY = RJTIME.IX; IF OTHERKEY = '' THEN OTHERKEY = '9999'
        IF THISKEY < OTHERKEY THEN DO
          INSPOS = IX
          LEAVE
        END
      END
      DO IX = RN TO INSPOS BY -1
        NI = IX + 1
        RJTIME.NI = RJTIME.IX
        RJNAME.NI = RJNAME.IX
        RJNOTE.NI = RJNOTE.IX
      END
      RJTIME.INSPOS = CTIME.CX
      RJNAME.INSPOS = CNAME.CX
      RJNOTE.INSPOS = NOTE
      RN = RN + 1
    END

    DO IX = 1 TO RN
      FDATE = CANDATE
      FDOW  = CANDOW
      FJOB  = RJNAME.IX
      FTIME = RJTIME.IX
      FNOTE = RJNOTE.IX
      ADDRESS ISPEXEC "TBADD" TBL
    END
  END
RETURN
./ ENDUP
@@
//STEP2 EXEC PGM=IEBUPDTE,PARM=NEW
//SYSPRINT DD SYSOUT=*
//SYSUT2   DD DSN=USER.JCL,DISP=(NEW,CATLG,DELETE),
//            SPACE=(TRK,(5,5,10)),
//            DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//            UNIT=SYSDA
//SYSIN    DD DATA,DLM=@@
./ ADD NAME=PAY001,LIST=ALL
//PAY001   JOB (OJS),'PAYROLL RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - STANDS IN FOR A PAYROLL BATCH RUN                *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.PAY001.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=REPORT01,LIST=ALL
//REPORT01 JOB (OJS),'PAYROLL REPORT',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - STANDS IN FOR A REPORT RUN DEPENDENT ON PAY001    *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.REPORT01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=ARCHIV01,LIST=ALL
//ARCHIV01 JOB (OJS),'ARCHIVE RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - STANDS IN FOR AN ARCHIVE STEP DEPENDENT ON       *
//* REPORT01 COMPLETING SUCCESSFULLY                              *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.ARCHIVE01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=MONTHE01,LIST=ALL
//MONTHE01 JOB (OJS),'MONTH-END RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES FREQ=MONTHEND CALENDAR TRIGGERING   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MONTHEND01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=QTRCLS01,LIST=ALL
//QTRCLS01 JOB (OJS),'QUARTERLY CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=QUARTERLY (MONTHS=MAR,JUN,SEP,   *
//* DEC, DOM=LAST) CALENDAR TRIGGERING. SCHEDULER KEY IS QTRCLOSE01  *
//* (10 CHARS - FINE FOR THE SCHEDULER'S OWN CONTROL TABLE) BUT      *
//* THE ACTUAL JOB CARD/MEMBER NAME MUST FIT MVS'S 8-CHARACTER       *
//* LIMIT, HENCE QTRCLS01 HERE AND THE EXPLICIT MEMBER=QTRCLS01      *
//* OVERRIDE IN OPENJES.CONTROL.                                      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.QTRCLS01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=MIDYEAR1,LIST=ALL
//MIDYEAR1 JOB (OJS),'SEMIANNUAL CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=SEMIANNUAL (MONTHS=JUN,DEC,      *
//* DOM=30) CALENDAR TRIGGERING. SCHEDULER KEY IS MIDYEAR01 (9       *
//* CHARS) BUT THE ACTUAL JOB CARD/MEMBER NAME MUST FIT MVS'S 8-      *
//* CHARACTER LIMIT, HENCE MIDYEAR1 HERE AND THE EXPLICIT             *
//* MEMBER=MIDYEAR1 OVERRIDE IN OPENJES.CONTROL.
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MIDYEAR1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=ANNUAL01,LIST=ALL
//ANNUAL01 JOB (OJS),'ANNUAL RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=YEARLY (MONTHS=JAN, DOM=1)       *
//* CALENDAR TRIGGERING. ANNUAL01 IS ALREADY EXACTLY 8 CHARACTERS,    *
//* SO NO MEMBER= OVERRIDE IS NEEDED IN OPENJES.CONTROL - UNLIKE      *
//* QTRCLS01/MIDYEAR1/SPECIAL1 ALONGSIDE IT.
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.ANNUAL01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=SPECIAL1,LIST=ALL
//SPECIAL1 JOB (OJS),'CUSTOM DATE RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=CUSTOM (DATES=20261127,          *
//* 20261225) CALENDAR TRIGGERING. SCHEDULER KEY IS SPECIAL01 (9      *
//* CHARS) BUT THE ACTUAL JOB CARD/MEMBER NAME MUST FIT MVS'S 8-
//* CHARACTER LIMIT, HENCE SPECIAL1 HERE AND THE EXPLICIT
//* MEMBER=SPECIAL1 OVERRIDE IN OPENJES.CONTROL.
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.SPECIAL1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=FEEDA01,LIST=ALL
//FEEDA01  JOB (OJS),'FEED A',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - MULTI-PREDECESSOR EXAMPLE, INDEPENDENT FEED "A".  *
//* RUNS ON ITS OWN TIME TRIGGER, UNRELATED TO FEEDB01. MERGE01     *
//* WAITS ON BOTH. SEE doc/learning-platform/02-dependencies.md.   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDA01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=FEEDB01,LIST=ALL
//FEEDB01  JOB (OJS),'FEED B',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - MULTI-PREDECESSOR EXAMPLE, INDEPENDENT FEED "B".  *
//* RUNS ON ITS OWN TIME TRIGGER, UNRELATED TO FEEDA01. MERGE01     *
//* WAITS ON BOTH. SEE doc/learning-platform/02-dependencies.md.   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDB01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=MERGE01,LIST=ALL
//MERGE01  JOB (OJS),'MERGE FEEDS',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - REQUIRES *BOTH* FEEDA01 AND FEEDB01 COMPLETE      *
//* (WAITFOR=FEEDA01,FEEDB01 IN OPENJES.CONTROL) - THE MULTI-      *
//* PREDECESSOR DEPENDENCY DEMONSTRATION. SEE                      *
//* doc/learning-platform/02-dependencies.md.                      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MERGE01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=CLOSEUS1,LIST=ALL
//CLOSEUS1 JOB (OJS),'US REGION CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - ONE OF THREE INDEPENDENT REGIONAL CLOSE JOBS.       *
//* GLCONSOL FIRES ONLY ONCE THIS, CLOSEEU1, AND CLOSEAP1 HAVE ALL   *
//* COMPLETED - THE THREE-WAY MULTI-PREDECESSOR, NO-TIME=            *
//* DEMONSTRATION. SEE doc/learning-platform/02-dependencies.md.      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.CLOSEUS1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=CLOSEEU1,LIST=ALL
//CLOSEEU1 JOB (OJS),'EU REGION CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - ONE OF THREE INDEPENDENT REGIONAL CLOSE JOBS.       *
//* GLCONSOL FIRES ONLY ONCE THIS, CLOSEUS1, AND CLOSEAP1 HAVE ALL   *
//* COMPLETED - THE THREE-WAY MULTI-PREDECESSOR, NO-TIME=            *
//* DEMONSTRATION. SEE doc/learning-platform/02-dependencies.md.      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.CLOSEEU1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=CLOSEAP1,LIST=ALL
//CLOSEAP1 JOB (OJS),'APAC REGION CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - ONE OF THREE INDEPENDENT REGIONAL CLOSE JOBS.       *
//* GLCONSOL FIRES ONLY ONCE THIS, CLOSEUS1, AND CLOSEEU1 HAVE ALL   *
//* COMPLETED - THE THREE-WAY MULTI-PREDECESSOR, NO-TIME=            *
//* DEMONSTRATION. SEE doc/learning-platform/02-dependencies.md.      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.CLOSEAP1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=GLCONSOL,LIST=ALL
//GLCONSOL JOB (OJS),'GL CONSOLIDATION',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEPENDS ON *ALL THREE* CLOSEUS1, CLOSEEU1, AND      *
//* CLOSEAP1 (WAITFOR=CLOSEUS1,CLOSEEU1,CLOSEAP1 IN                  *
//* OPENJES.CONTROL) - DELIBERATELY HAS NO TIME= FIELD AT ALL.       *
//* FIRES THE INSTANT THE LAST REGION REPORTS, WHATEVER TIME THAT     *
//* ACTUALLY IS, RATHER THAN WAITING FOR A SCHEDULED TIME ON TOP OF   *
//* THAT. SEE doc/learning-platform/02-dependencies.md.               *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.GLCONSOL.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=PROCESS1,LIST=ALL
//PROCESS1 JOB (OJS),'PROCESS FEED FILE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DATASET-TRIGGER DEMONSTRATION. FIRES ONLY ONCE     *
//* OJS.SAMPLE.FEEDFILE EXISTS (WAITFORDS= IN OPENJES.CONTROL) -    *
//* NO TIME= AT ALL, PURELY DATASET-DRIVEN. SEE                    *
//* doc/learning-platform/09-dataset-triggers.md.                  *
//*                                                                *
//* STEP2 DELETES THE FEED FILE AFTER "PROCESSING" IT - A REAL      *
//* DATASET-TRIGGERED JOB MUST CONSUME ITS TRIGGER (DELETE, RENAME, *
//* OR MOVE IT) OR IT WILL SEE THE SAME FILE STILL PRESENT AND       *
//* IMMEDIATELY RE-FIRE THE NEXT TIME THE SCHEDULER RESETS IT FOR A  *
//* NEW DAY (SEE OJSCHED'S DAILY ROLLOVER LOGIC).                    *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.PROCESS1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
//STEP2    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDFILE,DISP=(OLD,DELETE,DELETE)
./ ADD NAME=MAKEFEED,LIST=ALL
//MAKEFEED JOB (OJS),'SIMULATE FEED ARRIVAL',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* UTILITY JOB - NOT PART OF THE SCHEDULER ITSELF. SUBMIT THIS TO *
//* SIMULATE "THE FEED FILE ARRIVED" - CREATES OJS.SAMPLE.FEEDFILE, *
//* WHICH PROCESS1's WAITFORDS= IS WATCHING FOR. SEE                *
//* doc/learning-platform/09-dataset-triggers.md.                   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDFILE,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=MONITORA,LIST=ALL
//MONITORA JOB (OJS),'MONITOR SOURCE A',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - OR-CONDITION DEMONSTRATION, ONE OF TWO            *
//* INDEPENDENT MONITOR SOURCES. ALERT01 FIRES ONCE *EITHER*        *
//* THIS OR MONITORB COMPLETES. SEE                                *
//* doc/learning-platform/14-or-and-due-out.md.                    *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MONITORA.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=MONITORB,LIST=ALL
//MONITORB JOB (OJS),'MONITOR SOURCE B',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - OR-CONDITION DEMONSTRATION, ONE OF TWO            *
//* INDEPENDENT MONITOR SOURCES. ALERT01 FIRES ONCE *EITHER*        *
//* THIS OR MONITORA COMPLETES. SEE                                *
//* doc/learning-platform/14-or-and-due-out.md.                    *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MONITORB.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=ALERT01,LIST=ALL
//ALERT01  JOB (OJS),'OR-CONDITION ALERT',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - REQUIRES *EITHER* MONITORA OR MONITORB, NOT BOTH   *
//* (WAITFORANY=MONITORA,MONITORB IN OPENJES.CONTROL) - THE          *
//* OR-CONDITION DEPENDENCY DEMONSTRATION. SEE                       *
//* doc/learning-platform/14-or-and-due-out.md.                      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.ALERT01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=LATERPT1,LIST=ALL
//LATERPT1 JOB (OJS),'DUE-OUT DEMONSTRATION',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DUE-OUT (LATE-JOB) DEMONSTRATION. HAS DUEOUT=0615  *
//* IN OPENJES.CONTROL - IF IT HASN'T REACHED COMPLETE BY THEN,      *
//* LQ/RQMTS/FLOW ALL SHOW IT AS LATE INSTEAD OF ITS NORMAL QUEUE     *
//* CODE. SEE doc/learning-platform/14-or-and-due-out.md.             *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.LATERPT1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=EXTRACT1,LIST=ALL
//EXTRACT1 JOB (OJS),'DATA EXTRACT',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 1 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "PULL RAW DATA" IN A    *
//* GENERIC EXTRACT/VALIDATE/LOAD/NOTIFY/CLEANUP PIPELINE - NOT    *
//* TIED TO ANY SPECIFIC PRODUCT. SEE                              *
//* doc/learning-platform/07-capstone.md.                          *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.EXTRACT1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=VALIDAT1,LIST=ALL
//VALIDAT1 JOB (OJS),'DATA VALIDATE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 2 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "CHECK THE EXTRACTED    *
//* DATA" - SEE doc/learning-platform/07-capstone.md.              *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.VALIDAT1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=LOAD01,LIST=ALL
//LOAD01   JOB (OJS),'DATA LOAD',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 3 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "LOAD VALIDATED DATA     *
//* INTO ITS TARGET" - SEE doc/learning-platform/07-capstone.md.   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.LOAD01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=NOTIFY01,LIST=ALL
//NOTIFY01 JOB (OJS),'COMPLETION NOTIFY',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 4 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "TELL SOMEONE THE LOAD   *
//* FINISHED" - SEE doc/learning-platform/07-capstone.md.          *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.NOTIFY01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ADD NAME=CLEANUP1,LIST=ALL
//CLEANUP1 JOB (OJS),'WORK FILE CLEANUP',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - GENERIC PIPELINE STAGE 5 OF 5 FOR THE CA-7        *
//* LEARNING PLATFORM CAPSTONE. STANDS FOR "CLEAN UP WORK FILES     *
//* AFTER THE PIPELINE FINISHES" - SEE                             *
//* doc/learning-platform/07-capstone.md.                          *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.CLEANUP1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
./ ENDUP
@@
//STEP3 EXEC PGM=IEBGENER
//SYSPRINT DD SYSOUT=*
//SYSIN    DD DUMMY
//SYSUT2   DD DSN=OPENJES.CONTROL,DISP=(NEW,CATLG,DELETE),
//            SPACE=(TRK,(5,5)),
//            DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PS),
//            UNIT=SYSDA
//SYSUT1   DD DATA,DLM=@@
* OPENJES.CONTROL - SAMPLE JOB CONTROL TABLE (CA7-STYLE RELEASE)
* LINES BEGINNING WITH * ARE COMMENTS AND ARE IGNORED
*
* FIELDS RECOGNIZED:
*   JOB=name        START OF A NEW JOB DEFINITION
*   DSN=dsname      JCL LIBRARY CONTAINING MEMBER (DEFAULT USER.JCL)
*   MEMBER=member   JCL MEMBER NAME (DEFAULT = SAME AS JOB NAME).
*                   THE JOB=name ABOVE IS THIS SCHEDULER'S OWN KEY -
*                   IT CAN BE LONGER THAN 8 CHARACTERS (SEE
*                   MONTHEND01/QTRCLOSE01/MIDYEAR01/SPECIAL01 BELOW)
*                   SINCE IT'S JUST A CONTROL-TABLE STRING, NOT AN
*                   ACTUAL MVS DATASET/MEMBER NAME. BUT IF YOU OMIT
*                   MEMBER=, IT DEFAULTS TO THAT SAME NAME - WHICH
*                   MUST THEN ACTUALLY EXIST AS A REAL, <=8-
*                   CHARACTER PDS MEMBER. A JOB= LONGER THAN 8
*                   CHARACTERS *MUST* CARRY AN EXPLICIT MEMBER=
*                   POINTING AT A VALID SHORTER NAME, OR OJSSUB WILL
*                   NEVER FIND ITS JCL WHEN OJSCHED TRIES TO SUBMIT
*                   IT.
*   TIME=hhmm       TIME-OF-DAY TRIGGER (OMIT FOR DEPENDENCY-ONLY JOBS)
*   CYCLE=type      DAILY / WEEKLY / MONTHLY / QUARTERLY / SEMIANNUAL /
*                   YEARLY / CUSTOM   (CA-7 style schedule type)
*   DAYS=MON,TUE... USED WHEN CYCLE=WEEKLY
*   DOM=nn|LAST     DAY OF MONTH, USED WHEN CYCLE=MONTHLY/QUARTERLY/
*                   SEMIANNUAL/YEARLY  (LAST = LAST DAY OF THE MONTH)
*   MONTHS=JAN,...  USED WHEN CYCLE=QUARTERLY/SEMIANNUAL/YEARLY
*   DATES=YYYYMMDD,... USED WHEN CYCLE=CUSTOM
*   NEXT=name       DOCUMENTATION HINT - ACTUAL CHAINING USES WAITFOR=
*   COND=nnnn       HIGHEST ACCEPTABLE CONDITION CODE (DEFAULT 0000)
*   MAXRETRY=n      RETRY COUNT ON FAILURE/ABEND (DEFAULT 0)
*   WAITFOR=name[,name2,...]  ELIGIBLE ONLY AFTER *EVERY* NAMED JOB
*                   HAS COMPLETED SUCCESSFULLY (COMMA-SEPARATED LIST -
*                   A SINGLE NAME STILL WORKS EXACTLY AS BEFORE)
*   WAITFORDS=dsn[,dsn2,...]  ELIGIBLE ONLY ONCE *EVERY* NAMED DATASET
*                   EXISTS IN THE CATALOG (COMMA-SEPARATED LIST).
*                   CHECKED EVERY CYCLE - NO TIME= IS NEEDED, THOUGH
*                   ONE MAY BE COMBINED WITH IT (AND WITH WAITFOR=)
*                   IF THE JOB SHOULD ONLY FIRE AT/AFTER A SPECIFIC
*                   TIME *AND* ONCE THE DATASET(S) HAVE ARRIVED.
*   WAITFORANY=name[,name2,...]  ELIGIBLE ONCE *ANY ONE* NAMED JOB
*                   HAS COMPLETED (OR LOGIC - CONTRAST WITH WAITFOR=,
*                   WHICH IS AND LOGIC). MAY BE COMBINED WITH
*                   WAITFOR= ON THE SAME JOB - BOTH CONDITIONS MUST
*                   THEN HOLD (THE AND-LIST FULLY DONE, *AND* AT
*                   LEAST ONE OF THE OR-LIST DONE).
*   DUEOUT=hhmm     REAL CA-7 "LATE JOB" CONCEPT. IF THIS TIME PASSES
*                   AND THE JOB HASN'T REACHED COMPLETE, IT SHOWS
*                   QUEUE CODE LATE INSTEAD OF ITS NORMAL ONE
*                   (REQ/RDY/SCAN/ACT) - SEE
*                   doc/learning-platform/14-or-and-due-out.md.
*   STATUS=HELD|CANCELLED   SKIP THIS JOB UNTIL CHANGED BACK TO ACTIVE
*   HOLDDATE=YYYYMMDD   PAIRS WITH STATUS=HELD - AUTO-RELEASES ON OR
*                       AFTER THIS DATE. OMIT FOR AN INDEFINITE HOLD
*                       THAT ONLY A MANUAL RELEASE CLEARS.
*   DOC=text        ONE LINE OF FREE-TEXT JOB DOCUMENTATION (RECOVERY
*                   NOTES, CONTACTS, SPECIAL HANDLING) - CA-7'S OWN
*                   "DB.3" DOCUMENTATION CONCEPT. REPEAT UP TO 8 TIMES
*                   PER JOB, IN ORDER. MAINTAINED VIA THE JOB
*                   DOCUMENTATION SCREEN (MAIN MENU OPT 7 / OJSDOCX),
*                   NOT THE JOB DEFINITION SCREEN - SEE
*                   doc/CA7-FIDELITY.md.
*
JOB=PAY001
DSN=USER.JCL
MEMBER=PAY001
TIME=0800
CYCLE=WEEKLY
DAYS=MON,TUE,WED,THU,FRI
NEXT=REPORT01
COND=0000
MAXRETRY=2
DOC=RECOVERY: IF THIS ABENDS, CHECK THE PAYROLL FEED FILE FIRST -
DOC=MOST FAILURES TRACE BACK TO A LATE OR MALFORMED UPSTREAM FEED.
DOC=CONTACT: PAYROLL OPERATIONS, EXT 4455, BEFORE ESCALATING.
*
JOB=REPORT01
WAITFOR=PAY001
NEXT=ARCHIVE01
COND=0000
MAXRETRY=1
*
JOB=ARCHIVE01
MEMBER=ARCHIV01
WAITFOR=REPORT01
COND=0000
*
* MULTI-PREDECESSOR EXAMPLE - MERGE01 NEEDS *BOTH* FEEDA01 AND
* FEEDB01 COMPLETE, NOT JUST ONE. THEY RUN INDEPENDENTLY (EACH ITS
* OWN TIME TRIGGER, NO RELATION TO EACH OTHER OR TO PAY001/REPORT01/
* ARCHIVE01 ABOVE) AND CAN COMPLETE IN EITHER ORDER, OR EVEN ACROSS
* DIFFERENT SCHEDULER CYCLES - MERGE01 ONLY FIRES ONCE THE LAST OF
* THE TWO FINISHES. SEE doc/learning-platform/02-dependencies.md.
*
JOB=FEEDA01
TIME=0600
CYCLE=DAILY
COND=0000
*
JOB=FEEDB01
TIME=0615
CYCLE=DAILY
COND=0000
*
JOB=MERGE01
WAITFOR=FEEDA01,FEEDB01
COND=0000
*
* THREE-WAY MULTI-PREDECESSOR EXAMPLE, DELIBERATELY WITH *NO TIME=*
* AT ALL ON THE DEPENDENT JOB - GLCONSOL DEPENDS ON ALL THREE
* REGIONAL CLOSE JOBS (CLOSEUS1, CLOSEEU1, CLOSEAP1) AND FIRES THE
* INSTANT THE LAST ONE COMPLETES, WHATEVER TIME THAT ACTUALLY IS -
* NOT AT A SCHEDULED TIME. CONTRAST WITH MERGE01 ABOVE (TWO
* PREDECESSORS) TO SEE THIS SCALES TO ANY NUMBER, AND NOTICE
* GLCONSOL HAS NO TIME= FIELD WHATSOEVER - IF IT HAD ONE, IT WOULD
* HAVE TO WAIT FOR THAT SPECIFIC TIME *ON TOP OF* ALL THREE REGIONS
* COMPLETING, EVEN IF THEY ALL FINISHED HOURS EARLIER. SEE
* doc/learning-platform/02-dependencies.md.
*
JOB=CLOSEUS1
TIME=2200
CYCLE=DAILY
COND=0000
*
JOB=CLOSEEU1
TIME=1600
CYCLE=DAILY
COND=0000
*
JOB=CLOSEAP1
TIME=0900
CYCLE=DAILY
COND=0000
*
JOB=GLCONSOL
WAITFOR=CLOSEUS1,CLOSEEU1,CLOSEAP1
COND=0000
*
* DATASET-TRIGGER EXAMPLE - PROCESS1 HAS NO TIME= AT ALL. IT FIRES
* THE MOMENT OJS.SAMPLE.FEEDFILE EXISTS IN THE CATALOG, CHECKED EVERY
* SCHEDULER CYCLE. SUBMIT jcl/MAKEFEED.jcl TO SIMULATE THE FEED
* ARRIVING; PROCESS1 ITSELF DELETES THE FEED FILE AFTER "PROCESSING"
* IT, SO IT WON'T IMMEDIATELY REFIRE THE NEXT DAY ON A STALE FILE.
* SEE doc/learning-platform/09-dataset-triggers.md.
*
JOB=PROCESS1
WAITFORDS=OJS.SAMPLE.FEEDFILE
COND=0000
*
* OR-CONDITION EXAMPLE - ALERT01 FIRES ONCE *EITHER* MONITORA OR
* MONITORB COMPLETES, NOT BOTH - CONTRAST WITH MERGE01 ABOVE, WHICH
* NEEDS BOTH FEEDA01 AND FEEDB01 (AND LOGIC). WAITFORANY= IS OR
* LOGIC - COMBINABLE WITH WAITFOR= ON THE SAME JOB IF YOU WANT BOTH
* AN AND-LIST AND AN OR-LIST TO APPLY AT ONCE. SEE
* doc/learning-platform/14-or-and-due-out.md.
*
JOB=MONITORA
TIME=0700
CYCLE=DAILY
COND=0000
*
JOB=MONITORB
TIME=0730
CYCLE=DAILY
COND=0000
*
JOB=ALERT01
WAITFORANY=MONITORA,MONITORB
COND=0000
*
* LATE-JOB (DUE-OUT) EXAMPLE - LATERPT1 HAS DUEOUT=0615. IF IT
* HASN'T REACHED COMPLETE BY THEN, LQ/RQMTS/FLOW ALL SHOW IT AS
* LATE INSTEAD OF REQ/RDY/ACT. EDIT DUEOUT= TO A FEW MINUTES IN THE
* PAST TO SEE THIS IMMEDIATELY, RATHER THAN WAITING FOR REAL TIME TO
* PASS 06:15. SEE doc/learning-platform/14-or-and-due-out.md.
*
JOB=LATERPT1
TIME=0600
CYCLE=DAILY
DUEOUT=0615
COND=0000
*
JOB=MONTHEND01
MEMBER=MONTHE01
TIME=2000
CYCLE=MONTHLY
DOM=LAST
COND=0004
*
JOB=QTRCLOSE01
MEMBER=QTRCLS01
TIME=1800
CYCLE=QUARTERLY
MONTHS=MAR,JUN,SEP,DEC
DOM=LAST
COND=0000
*
JOB=MIDYEAR01
MEMBER=MIDYEAR1
TIME=0600
CYCLE=SEMIANNUAL
MONTHS=JUN,DEC
DOM=30
COND=0000
*
JOB=ANNUAL01
TIME=0100
CYCLE=YEARLY
MONTHS=JAN
DOM=1
COND=0000
*
JOB=SPECIAL01
MEMBER=SPECIAL1
TIME=1200
CYCLE=CUSTOM
DATES=20261127,20261225
COND=0000
*
JOB=MAINT01
DSN=USER.JCL
MEMBER=PAY001
TIME=0900
CYCLE=DAILY
COND=0000
STATUS=HELD
HOLDDATE=20260901
* MAINT01 IS HELD UNTIL 2026-09-01; OJSCHED AUTO-RELEASES IT THE
* FIRST CYCLE ON OR AFTER THAT DATE. LEAVE HOLDDATE= OUT ENTIRELY
* (JUST STATUS=HELD) FOR AN INDEFINITE HOLD THAT ONLY A MANUAL
* RELEASE (VIA THE MONITOR SCREEN'S "R" LINE COMMAND, OR MENU
* OPTION 3) WILL CLEAR.
*
* -----------------------------------------------------------------
* CA-7 LEARNING PLATFORM CAPSTONE - A REALISTIC MULTI-STAGE PIPELINE.
* GENERIC EXTRACT/VALIDATE/LOAD/NOTIFY/CLEANUP STAGES, DELIBERATELY
* NOT TIED TO ANY SPECIFIC PRODUCT - SEE
* doc/learning-platform/07-capstone.md. THE CHAIN IS DELIBERATELY
* LINEAR (EACH JOB WAITFOR= THE PREVIOUS ONE) SO THE WHOLE PIPELINE
* PLAYS OUT AS ONE WATCHABLE CASCADE.
* -----------------------------------------------------------------
JOB=EXTRACT1
TIME=0500
CYCLE=DAILY
COND=0000
*
JOB=VALIDAT1
WAITFOR=EXTRACT1
COND=0000
*
JOB=LOAD01
WAITFOR=VALIDAT1
COND=0000
*
JOB=NOTIFY01
WAITFOR=LOAD01
COND=0000
*
JOB=CLEANUP1
WAITFOR=NOTIFY01
COND=0000
@@
//STEP4 EXEC PGM=IEBUPDTE,PARM=NEW
//SYSPRINT DD SYSOUT=*
//SYSUT2   DD DSN=OJS.PANELS,DISP=(NEW,CATLG,DELETE),
//            SPACE=(TRK,(5,5,10)),
//            DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//            UNIT=SYSDA
//SYSIN    DD DATA,DLM=@@
./ ADD NAME=OJSMENU,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
)BODY
%OJSMENU  -------------- OPENJES SCHEDULER - MAIN MENU --------------%
+          MAINFRAME BATCH JOB AUTOMATION SUBSYSTEM
%COMMAND ===>_ZCMD
+
+  OPTION ===>_OPT
+
+    1 +JOB DEFINITION    +- ADD, UPDATE, OR BROWSE SCHEDULED JOBS
+    2 +JOB MONITOR       +- STATUS, JOBID, LAST RUN TIME, RETURN CODE
+    3 +HOLD / RELEASE    +- SUSPEND (OPTIONALLY TILL A DATE) OR RESUME
+    4 +DEMAND            +- FORCE A JOB TO RUN RIGHT NOW
+    5 +RUN HISTORY       +- LRLOG-STYLE AUDIT TRAIL, FILTERABLE (LH)
+    6 +JOB FLOW          +- PREDECESSOR/SUCCESSOR TREE (FLOW)
+    7 +JOB DOCUMENTATION +- RECOVERY NOTES, CONTACTS (CA-7'S "DB.3")
+    8 +FORECAST          +- WHAT WILL RUN OVER THE NEXT N DAYS (FRC)
+
+  (RERUN, RERUN FROM TOP, AND FORCE COMPLETE ARE LINE COMMANDS ON THE
+   JOB MONITOR SCREEN - OPTION 2)
+
+    X +EXIT
+
+PROJECT: OPENJES SCHEDULER (OJS)  +TODAY:+&OJSDAY   +TIME:+&ZTIME
)INIT
  IF (&OPT = ' ')
    &OPT = ' '
  .CURSOR = OPT
)PROC
  IF (&OPT NE ' ' AND &OPT NE 1 AND &OPT NE 2 AND &OPT NE 3 AND ,
      &OPT NE 4 AND &OPT NE 5 AND &OPT NE 6 AND &OPT NE 7 AND ,
      &OPT NE 8 AND &OPT NE X AND &OPT NE x)
    &OPT = ' '
)END
./ ADD NAME=OJSJOBP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSJOBP  ------------- OPENJES SCHEDULER - JOB DEFINITION ----------%
%COMMAND ===>_ZCMD                   +SCROLL===>_ZAMT
+E or S = OPEN   D or DEL = DELETE   ADD = NEW   PF3 = SAVE EXIT
+CMD  +JOBNAME   +STATUS   +JCL DATA SET     +MEMBER  +TIME  +CYCLE    
)MODEL
_LCMD #JOBNAME   #JSTATUS  #DSN              #MEMBER  #JTIME #CYCLE    
)INIT
  IF (&ZAMT = ' ')
    &ZAMT = 'PAGE'
)REINIT
)PROC
)END
./ ADD NAME=OJSJOBE,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
)BODY
%OJSJOBE  ------------- OPENJES SCHEDULER - JOB DETAIL -----------%
+JOB NAME . . . : &JOBNAME
+STATUS . . . . : _JSTATUS     ++HELD DATE . : _HOLDDATE  +
+JCL DATA SET . : _DSN                                        +
+JCL MEMBER . . : _MEMBER   ++TIME . . . . . : _JTIME  +
+COND CODE . . : _COND  ++MAXRETRY . . : _MAXRTRY  +
+CYCLE . . . . : _CYCLE     ++DUE OUT . . . : _DUEOUT  +
+NEXT JOB . . . : _NEXTJOB    +
+DAYS . . . . . : _DAYS                        +
+DOM . . . . . : _DOM     ++MONTHS . . . . : _MONTHS      +
+DATES . . . . : _DATES               +
+WAITFOR (ALL) .: _WAITFOR                   +
+WAITFOR (ANY) .: _WFANY             +
+WAITFOR DSN . : _WFDS                    +
+PF3=CANCEL   ENTER=SAVE
)INIT
)PROC
)END
./ ADD NAME=OJSADDP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
)BODY
%OJSADDP  -------------- OPENJES SCHEDULER - NEW JOB --------------%
+ENTER A UNIQUE JOB NAME (UP TO 8 CHARACTERS)
+JOB NAME . . . : _ADDNEW  +
+PF3=CANCEL   ENTER=ADD
)INIT
)PROC
)END
./ ADD NAME=OJSMONP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSMONP  --------------- OPENJES SCHEDULER - JOB MONITOR ------------%
%COMMAND ===>_ZCMD                   +SCROLL===>_ZAMT
+CMD: D-DEMAND  H-HOLD  R-RELEASE  CX-CANCEL  RR-RERUN  RT-RERUN/TOP
+     FC-FORCE  RQ-REQMTS   CMD: LQ / LQ,Q=req|rdy|act|scan|late
+SHOWING:+&FILTMSG
+CMD +JOBNAME   +Q   +TY  +JOBID   +STAT   +RC  +DATE    +DSN          
)MODEL
_LCMD#JOBNAME   #JQUE#JTY #JOBID   #JSTAT  #JRC #JDT     #JDSN         
)INIT
)REINIT
)PROC
)END
./ ADD NAME=OJSPRM,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
)BODY
%OJSPRM  ----------------------- OPENJES SCHEDULER -------------------%
+
+  JOB NAME. . . :+&ZPRMJOB
+
+  &ZPRMTXT
+
+  VALUE ===>_PRMVAL
+
+PF3=CANCEL  ENTER=CONFIRM
)INIT
  &PRMVAL = ' '
)PROC
)END
./ ADD NAME=OJSRQD,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)   INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)   INTENS(LOW)  COLOR(BLUE)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSRQD  ------------------- REQUIREMENTS DISPLAY (RQMTS) ------------%
+
+  JOB NAME. . . :+#RQJOB          +QUEUE:+#RQQ
+
+  #RQTXT1
+
+  #RQTXT2
+
+  #RQTXT3
+
+PF3=RETURN
)INIT
)PROC
)END
./ ADD NAME=OJSLRLP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSLRLP  ------------- OPENJES SCHEDULER - RUN HISTORY (LRLOG) ------%
%COMMAND ===>_ZCMD                   +SCROLL===>_ZAMT
+CMD: LH / LH,JOB=name / LH,EVENT=code / LH,DATE=yyyymmdd (LH=CLEAR)
+SHOWING:+&FILTMSG
+DATE     TIME JOBNAME  EVENT     JESID    RC   DETAIL
)MODEL
#JDATE   #JTIME #JOBNAME #JEVENT  #JJESID  #JRC #JDETAIL               
)INIT
)REINIT
)PROC
)END
./ ADD NAME=OJSFLOWP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSFLOWP  ------------ OPENJES SCHEDULER - JOB FLOW (STRUCTURE) -----%
%COMMAND ===>_ZCMD                   +SCROLL===>_ZAMT
+CMD: FLOW / FLOW,JOB=name  (BARE FLOW = SHOW EVERY ROOT FULL TREE)
+SHOWING:+&FILTMSG
+
)MODEL
#FLINE
)INIT
)REINIT
)PROC
)END
./ ADD NAME=OJSDOCP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(OFF)
)BODY
%OJSDOCP  -------------- OPENJES SCHEDULER - JOB DOCUMENTATION -------%
+
+  JOB NAME. . . :+&ZDOCJOB
+
+  RECOVERY NOTES, CONTACTS, SPECIAL HANDLING - UP TO 8 LINES (CA-7'S
+  OWN "JOB DOCUMENTATION" CONCEPT - SEE doc/CA7-FIDELITY.md):
+
+  1 ===>_DOCL1
+  2 ===>_DOCL2
+  3 ===>_DOCL3
+  4 ===>_DOCL4
+  5 ===>_DOCL5
+  6 ===>_DOCL6
+  7 ===>_DOCL7
+  8 ===>_DOCL8
+
+PF3=SAVE+RETURN
)INIT
)PROC
)END
./ ADD NAME=OJSFRCP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSFRCP  ------------- OPENJES SCHEDULER - FORECAST -------------%
%COMMAND ===>_ZCMD                   +SCROLL===>_ZAMT
+CMD: FRC  /  FRC,DAYS=n   (BARE FRC = DEFAULT 7-DAY LOOKAHEAD)
+SHOWING:+&FILTMSG
+DATE     DOW JOBNAME  TIME NOTE
)MODEL
#FDATE   #FDOW #FJOB    #FTIME #FNOTE               
)INIT
)REINIT
)PROC
)END
./ ADD NAME=OJSHOLDP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSHOLDP  ------------- OPENJES SCHEDULER - HOLD / RELEASE ---------%
+
+ ENTER JOB NAME, NEW STATUS, AND OPTIONAL HOLD DATE
+
+ JOB NAME  . . . : _HJOB        +
+ NEW STATUS  . . : _HACT        +(ACTIVE, HELD, OR CANCELLED)
+ HOLD DATE . . . : _HDATE       +(YYYYMMDD; HELD ONLY; BLANK=NO LIMIT)
+
+ #HMSG                                        +
+ PF3=CANCEL   ENTER=CONFIRM
)INIT
 .CURSOR = HJOB
)PROC
)END
./ ADD NAME=OJSDEMNP,LIST=ALL
)ATTR DEFAULT(%+_)
 %  TYPE(TEXT)  INTENS(HIGH) COLOR(WHITE)
 +  TYPE(TEXT)  INTENS(LOW)  COLOR(BLUE)
 _  TYPE(INPUT) INTENS(HIGH) COLOR(TURQ)  CAPS(ON)
 #  TYPE(OUTPUT) INTENS(HIGH) COLOR(YELLOW)
)BODY
%OJSDEMNP  --------------- OPENJES SCHEDULER - DEMAND ---------------%
+
+ ENTER THE JOB NAME TO RUN RIGHT NOW
+
+ JOB NAME . . . : _DJOB        +
+
+ #HMSG                                        +
+
+ PF3=CANCEL   ENTER=DEMAND
)INIT
 .CURSOR = DJOB
)PROC
)END
./ ENDUP
@@
//STEP5 EXEC PGM=IEBUPDTE,PARM=NEW
//SYSPRINT DD SYSOUT=*
//SYSUT2   DD DSN=OJS.MSGS,DISP=(NEW,CATLG,DELETE),
//            SPACE=(TRK,(5,5,5)),
//            DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//            UNIT=SYSDA
//SYSIN    DD DATA,DLM=@@
./ ADD NAME=OJS00,LIST=ALL
OJS001 'INVALID OPTION - ENTER 1 THROUGH 8 OR X'
OJS002 'ENTER JOB NAME, ACTION, AND OPTIONAL HOLD DATE'
OJS003 'ACTION MUST BE ACTIVE, HELD, OR CANCELLED'
OJS004 'JOB NOT FOUND IN OPENJES.CONTROL'
OJS005 'JOB STATUS UPDATED'
OJS006 'JOB DEMANDED AND SUBMITTED'
OJS007 'DEMAND FAILED - SEE OPENJES.LOG'
./ ENDUP
@@
//STEP6 EXEC PGM=IEBUPDTE,PARM=NEW
//SYSPRINT DD SYSOUT=*
//SYSUT2   DD DSN=OJS.LEARN,DISP=(NEW,CATLG,DELETE),
//            SPACE=(TRK,(10,10,10)),
//            DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//            UNIT=SYSDA
//SYSIN    DD DATA,DLM=@@
./ ADD NAME=LP00STR,LIST=ALL
# CA-7 Learning Platform - Start Here

This is a hands-on curriculum for learning enterprise workload
automation concepts (the kind CA-7, Control-M, and IBM Workload
Scheduler are built around) using OpenJES Scheduler on your own
Hercules/TK4-/TK5 lab. **Read `doc/NOTICE.md` first if you haven't.**

## Prerequisites

- A working Hercules instance running MVS 3.8J (TK4- or TK5), with
  ISPF available.
- OJS installed per the main `README.md` (run `OJSINST.jcl`, then
  load source via `OJSBUILD.jcl` or the AWS tape - see that README).
- Before starting ISPF in a fresh TSO session, allocate the OJS
  libraries at the `READY` prompt:

  ```
  EX 'OJS.EXEC(OJSLIB)'
  ```

  Then start `ISPF` and press `O` or `M` (not `OJSPANEL` directly).
- The sample `OPENJES.CONTROL` loaded as shipped - every lesson below
  assumes the sample jobs (`PAY001`, `REPORT01`, `ARCHIVE01`,
  `MONTHEND01`, `QTRCLOSE01`, `MIDYEAR01`, `ANNUAL01`, `SPECIAL01`,
  `MAINT01`, `FEEDA01`, `FEEDB01`, `MERGE01`, `CLOSEUS1`, `CLOSEEU1`,
  `CLOSEAP1`, `GLCONSOL`, `PROCESS1`, `MONITORA`, `MONITORB`,
  `ALERT01`, `LATERPT1`, `EXTRACT1`, `VALIDAT1`, `LOAD01`,
  `NOTIFY01`, `CLEANUP1`) are present, plus the
  utility job `jcl/MAKEFEED.jcl` used in lesson 9.
- Comfort with basic TSO/ISPF navigation. This platform does not
  re-teach ISPF itself.

The `asm/` V1.1 Assembler preview is **not** used by the REXX/ISPF
scheduler or by this curriculum. Skip it unless you are specifically
studying the optional, higher-risk event-driven wake-up layer.

## Is this intermediate level?

Yes, if you already know basic TSO/ISPF navigation and what a batch
job/JCL member is. It does **not** re-teach ISPF, JCL syntax, or REXX.
It **does** take you from "edit a job in a list" to dependency chains,
calendar cycles, operator overrides, dataset triggers, audit history,
job flow, and a full pipeline capstone.

A good core path is lessons 1-8 (about a full day of relaxed work),
then 9-14 for the advanced trigger and documentation features. Read
the matching source as you go: `rexx/OJSCHED.rexx` for the engine,
`rexx/OJSJOBED.rexx`/`OJSMONX.rexx` for the screens, `panels/*.panel`
for the layouts, and `OPENJES.CONTROL` for the schedule data.

## How the lessons are organized

Each lesson follows the same shape: an **objective** (the CA-7 concept
being taught), a **setup** step if anything needs to be true first, a
**walkthrough** of exact actions to take, an **expected outcome** you
should actually observe, and a **check your understanding** prompt.
They build on each other in order - do them in sequence the first
time through.

| # | Lesson | Concept |
|---|---|---|
| 1 | `01-getting-started.md` | Defining and running your first job |
| 2 | `02-dependencies.md` | `WAITFOR=` chains, cascade firing, and
multi-predecessor requirements |
| 3 | `03-calendar-scheduling.md` | `CYCLE=` types - daily through
custom |
| 4 | `04-hold-release-cancel.md` | Suspending and resuming scheduled
work |
| 5 | `05-rerun-force-complete.md` | The operator's override toolkit |
| 6 | `06-queue-maintenance.md` | `LQ` and `RQMTS` - seeing *why*, not
just *what* |
| 7 | `07-capstone.md` | A full generic multi-stage pipeline, start to
finish |
| 8 | `08-run-history.md` | The structured audit trail (LRLOG) -
reviewing everything you just did |
| 9 | `09-dataset-triggers.md` | `WAITFORDS=` - triggering off a file's
arrival instead of time or a job |
| 10 | `10-job-flow.md` | The full predecessor/successor tree at a
glance |
| 11 | `11-job-types.md` | `AUTO`/`RUN`/`DEMAND` job types and the
`SSCN` scheduled-scan lookahead |
| 12 | `12-custom-jobs.md` | Build and run a job you name yourself, not
from the sample set |
| 13 | `13-job-documentation.md` | CA-7's own "DB.3" concept, and why
this screen updates the control table differently |
| 14 | `14-or-and-due-out.md` | `WAITFORANY=` OR-condition triggers and
`DUEOUT=` late-job tracking |

## A note on realism vs. simplification

A few places in this curriculum simplify something real CA-7 does
more elaborately, and each lesson says so explicitly rather than
letting you assume more precision than exists:

- The capstone's final cleanup stage uses `WAITFOR=` for teaching
  clarity where a real multi-branch pipeline might trigger cleanup
  off a time window instead - see lesson 7.

None of these change the *concepts* being taught; they're documented
so you leave with an accurate picture of where this project's model
ends and full CA-7 begins.
./ ADD NAME=LP01BAS,LIST=ALL
# Lesson 1 - Getting Started

**Objective:** Define a job through the CA-7-style Job Definition
screen, understand what each field means, and watch it actually run.

## Setup

None - you're starting from the sample `OPENJES.CONTROL`.

## Walkthrough

1. At the TSO `READY` prompt, allocate the OJS libraries:
   `EX 'OJS.EXEC(OJSLIB)'`. Start ISPF, press `O` or `M`, and choose
   option **1 - Job Definition**.
2. Page through the sample jobs with PF7/PF8. Stop on `PAY001` and
   read every field: `DSN`/`MEMBER` (where its JCL lives), `TIME`
   (when it fires), `CYCLE`/`DAYS` (which days that time applies),
   `COND` (the highest return code still counted as success),
   `MAXRETRY` (how many automatic retries on failure), `WAITFOR`
   (blank here - `PAY001` is time-triggered, not dependency-triggered).
3. Type `ADD` on the command line, enter `LESSON1` at the NEW JOB
   prompt, and press ENTER. The detail panel opens. Fill in
   `DSN=USER.JCL`, `MEMBER=PAY001` (reusing the sample JCL - you're
   testing the *scheduler*, not writing new COBOL), `CYCLE=DAILY`,
   and a `TIME=` a few minutes ahead of your system clock. Leave
   everything else blank. Press ENTER to save the row, then PF3 on
   the list to save the whole control table. (PF3 in the detail panel
   cancels that row's edits.)
4. Submit `OJSCHED.jcl` once before that time arrives - confirm
   nothing happens yet (check `OPENJES.LOG`).
5. Wait for the time to arrive, submit `OJSCHED.jcl` again.

## Expected outcome

`OPENJES.LOG` shows `LESSON1 SUBMITTED <jobid>`, and you can find that
job in the JES2 queue (via `$D` or SDSF if you have it). Go back to
the Job Monitor screen (option 2) and confirm `LESSON1` shows queue
`ACT` while it's running, then `DONE` once it completes.

## Check your understanding

- What would have happened if you'd left `TIME=` blank on `LESSON1`?
  (Hint: re-read how `WAITFOR=`-less, `TIME=`-less jobs are treated in
  `OJSCHED`'s pass 2 - they're never picked up by the time-trigger
  check at all. A job needs *either* a `TIME=` or a `WAITFOR=` to ever
  run; one with neither just sits `PENDING` forever.)
- Why did the first `OJSCHED.jcl` run do nothing for `LESSON1`?
./ ADD NAME=LP02DEP,LIST=ALL
# Lesson 2 - Dependencies and Chains

**Objective:** Understand `WAITFOR=` and watch a dependency chain
cascade automatically.

## Setup

The sample `PAY001` -> `REPORT01` -> `ARCHIVE01` chain: `REPORT01` has
`WAITFOR=PAY001`, and `ARCHIVE01` has `WAITFOR=REPORT01`. Neither has
a `TIME=` - they only run because something they depend on completed.

Also present: `FEEDA01`, `FEEDB01`, and `MERGE01` - used later in this
lesson to demonstrate a job with more than one predecessor. Also
`CLOSEUS1`, `CLOSEEU1`, `CLOSEAP1`, and `GLCONSOL` - used later still
to push that same idea to three predecessors, and to make a specific
point about time.

## Walkthrough

1. On the Job Monitor screen, type `LQ,JOB=REPORT01` (you'll learn
   `LQ` properly in lesson 6, but it's the fastest way to check one
   job right now). Confirm its queue is `REQ` if `PAY001` hasn't run
   yet today, or `RDY` if `PAY001` already completed.
2. If needed, demand `PAY001` directly: line command `D` on its row.
3. Submit `OJSCHED.jcl` repeatedly (a few seconds apart) and watch
   `OPENJES.LOG`. You should see, in order: `PAY001 SUBMITTED`,
   `PAY001 COMPLETED`, `REPORT01 SUBMITTED` (fired automatically),
   `REPORT01 COMPLETED`, `ARCHIVE01 SUBMITTED`, `ARCHIVE01 COMPLETED`.
4. Re-check `LQ,JOB=REPORT01` - it should now show `DONE`.

## Expected outcome

You never demanded or submitted `REPORT01` or `ARCHIVE01` yourself -
`OJSCHED`'s `FIRECHILDREN` routine did it, purely because their
predecessor completed successfully within the `COND=` limit.

## Multi-predecessor dependencies

`WAITFOR=` can name more than one job, comma-separated - the sample
`MERGE01` needs *both* `FEEDA01` and `FEEDB01` complete, not just one.
`WAITFOR=FEEDA01,FEEDB01` in `OPENJES.CONTROL` is all it takes; a
single name still works exactly as it always has.

1. `LQ,JOB=MERGE01` - confirm queue `REQ` (assuming neither feed has
   run yet today).
2. Demand `FEEDA01` only (`D`), let it complete, then `LQ,JOB=MERGE01`
   again - still `REQ`. One requirement satisfied isn't enough.
3. `RQMTS,JOB=MERGE01` (or line command `RQ`). Confirm it lists
   *both* `FEEDA01(COMPLETE)` and `FEEDB01(PENDING)` - or whatever
   `FEEDB01`'s actual status is - and separately calls out
   `FEEDB01` under "STILL OUTSTANDING."
4. Demand `FEEDB01`, let it complete, then check `MERGE01` again -
   now `RDY`, and `OJSCHED.jcl` will submit it on the next cycle.
5. Confirm `OPENJES.LOG` never shows `MERGE01 SUBMITTED` until *after*
   the second feed's completion line - the order the two feeds
   complete in doesn't matter, only that both eventually do.

## Three predecessors, and why GLCONSOL has no TIME= at all

`WAITFOR=` scales to any number of names, not just two - `GLCONSOL`
needs `CLOSEUS1`, `CLOSEEU1`, *and* `CLOSEAP1` all complete
(`WAITFOR=CLOSEUS1,CLOSEEU1,CLOSEAP1`). More importantly, look at
`GLCONSOL`'s control-table entry: **there's no `TIME=` field on it at
all.** That's deliberate, and it's the whole point of this example.

1. `LQ,JOB=GLCONSOL` - confirm `REQ`. `RQMTS,JOB=GLCONSOL` - confirm
   it lists all three regional jobs, not two.
2. Demand `CLOSEUS1` and `CLOSEEU1` (each `D`, let them complete),
   leave `CLOSEAP1` alone. `LQ,JOB=GLCONSOL` - still `REQ`. Two out
   of three isn't enough, exactly like `MERGE01` needed both feeds.
3. Demand `CLOSEAP1`, let it complete. Run `OJSCHED.jcl`. Confirm
   `GLCONSOL` fires **immediately on that cycle** - not on some
   later cycle, not waiting for any particular time of day.
4. Now think about what *would* happen if `GLCONSOL` had, say,
   `TIME=2359` in addition to its `WAITFOR=`. If all three regions
   happened to finish by 14:00, `GLCONSOL` would still sit in `REQ`
   until 23:59 arrived - the `TIME=` condition and the `WAITFOR=`
   condition would *both* have to hold at once, exactly like
   `WAITFORDS=` combining with `TIME=` in lesson 9. Omitting `TIME=`
   entirely is what makes `GLCONSOL` fire the instant it's actually
   ready, rather than the instant it's ready *and* a clock also
   agrees.

## Check your understanding

- What happens to `REPORT01` if `PAY001` fails (return code above its
  `COND=` limit) instead of completing? (Hint: look at `HANDLEFAIL`
  and where `FIRECHILDREN` is - and isn't - called from `OJSCHED`.)
- `FIRECHILDREN` is called every time *any* predecessor completes -
  including ones that turn out not to be enough on their own. Read
  `ALLREQDONE` in `OJSCHED.rexx`. Why is it safe to call
  `FIRECHILDREN` after `FEEDA01` completes even though `MERGE01` isn't
  ready yet - what stops it from firing early?
- `OJSRRTOP` (rerun-from-top) treats a job as a "descendant" if *any
  one* of its possibly-several predecessors is in the reset set -
  not all of them. Walk through why that's the correct behavior using
  `MERGE01`: if you `RT` on `FEEDA01` alone, should `MERGE01` reset
  too, even though `FEEDB01` isn't being rerun?
- `GLCONSOL` has no `TIME=` and no `CYCLE=` at all. Look back at how
  `OJSMONX` classifies a `PENDING` job's `TY` (job type) column - is
  `GLCONSOL` `AUTO` or `RUN`? Now reconcile that against the fact
  that it *does* fire completely unattended once its three
  predecessors complete. What does this tell you about what `AUTO`
  actually means in this project - is it "has a `TIME=`," or
  something broader?
./ ADD NAME=LP03CYC,LIST=ALL
# Lesson 3 - Calendar Scheduling

**Objective:** Understand every `CYCLE=` type and how to verify each
one without literally waiting a year for `YEARLY` to fire - including
the Forecast screen, which does exactly that projection for you.

## Setup

The sample control table has one job per cycle type: `PAY001`
(`WEEKLY`), `MONTHEND01` (`MONTHLY`, `DOM=LAST`), `QTRCLOSE01`
(`QUARTERLY`), `MIDYEAR01` (`SEMIANNUAL`), `ANNUAL01` (`YEARLY`),
`SPECIAL01` (`CUSTOM`).

## Walkthrough

1. Open each of those six jobs on the Job Definition screen and read
   their `CYCLE=`/`DAYS=`/`DOM=`/`MONTHS=`/`DATES=` fields alongside
   the field-reference comments at the top of `OPENJES.CONTROL.txt`.
2. You can't wait for `QUARTERLY`/`SEMIANNUAL`/`YEARLY` to actually
   arrive in a lesson. Instead, **read `OJSCYC.rexx`** end to end -
it's
   short - and trace through each cycle type by hand against today's
   actual date. For `QTRCLOSE01` (`MONTHS=MAR,JUN,SEP,DEC`,
   `DOM=LAST`), work out: is today one of those months? Is today the
   last day of the month? Would `OJSCYC` return 1 or 0 today?
3. For a cycle type you *can* test same-day: temporarily edit
   `SPECIAL01`'s `DATES=` to include today's date (`YYYYMMDD`), and
   its `TIME=` to a few minutes ahead. Run `OJSCHED.jcl` and confirm
   it fires. Change `DATES=` back afterward.
4. Step 2 asked you to hand-trace `QTRCLOSE01`, `MIDYEAR01`, and
   `ANNUAL01` against today's date since you can't wait months or
   years for them to actually arrive. **Main menu, option 8 -
   Forecast** - does exactly that hand-tracing for you, projected
   forward. Bare `FRC` shows the next 7 days; try `FRC,DAYS=31` to
   cover a full month. Find `MONTHEND01` in the output - confirm the
   date shown is genuinely the last calendar day of whichever month
   it lands in, not just "some day in that month." If none of
   `QTRCLOSE01`/`MIDYEAR01`/`ANNUAL01` show up within your window,
   that's correct, not a bug - widen `DAYS=` until one of their
   actual occurrences comes into view, and compare that date against
   what you worked out by hand in step 2.

## Expected outcome

You can explain, for any given `CYCLE=` value and today's date,
exactly what `OJSCYC` would return - by reading the code, not by
waiting for real time to pass.

## Check your understanding

- `MONTHEND01` uses `DOM=LAST`. What REXX call inside `OJSCYC`
  actually resolves "last day of the month," and where does *that*
  logic live? (It's not in `OJSCYC` itself.)
- The monitor screen now checks real time eligibility, not just
  cycle eligibility. Pick a job with a `TIME=` a few hours from now
  (edit one temporarily if nothing fits), and confirm `LQ,JOB=` shows
  `REQ` - then edit the `TIME=` to a few minutes in the past, refresh
  the screen, and confirm it flips to `RDY` without you touching
  anything else. `RQMTS` on the same job should explain which
  specific condition (time or cycle) is still unmet at each stage.
- `OJSCYC` and `OJSCAL` were both originally hard-wired to evaluate
  only *today* - every internal call used `DATE('S')`/`DATE('W')`/
  etc. with no date argument. Forecast needed to ask "would this
  match on some future date" instead, and got that by adding one
  *optional* trailing parameter to each, defaulting to today when
  omitted. Look at `OJSCHED`'s own call to `OJSCYC` (unchanged,
  still five arguments) versus `OJSFRCX`'s (six). Why does adding an
  optional parameter at the *end* of an argument list guarantee every
  existing caller keeps working without being touched at all?
./ ADD NAME=LP04HOLD,LIST=ALL
# Lesson 4 - Hold, Release, Cancel

**Objective:** Suspend and resume scheduled work the way an operator
actually would - including CA-7's two distinct flavors of hold.

## Setup

`MAINT01` in the sample control table ships `STATUS=HELD` with
`HOLDDATE=20260901` - already set up for this lesson.

## Walkthrough

1. Job Monitor screen, `LQ,JOB=MAINT01` - confirm queue `HLD`.
2. Job Definition screen, page to `MAINT01`, confirm you can see both
   `STATUS=HELD` and the `HELD UNTIL DATE` field showing `20260901`.
3. Pick a *different* sample job (not `MAINT01`) and try the monitor
   screen's `H` line command on it. When prompted, leave the date
   blank and confirm - this is an **indefinite** hold.
4. Run `OJSCHED.jcl` a few times and confirm that job never fires no
   matter what its `TIME=`/`CYCLE=` says. An indefinite hold only
   clears manually.
5. Use line command `R` on it. Confirm queue flips back to `RDY` (or
   `REQ` if it has an unmet dependency) and it becomes eligible again.
6. Try `H` again on the same job, this time entering a date a few
   minutes from now (system-testing shortcut - `HOLDDATE=` only
   checks the date part, not time, so for a *real* multi-day test
   you'd use tomorrow's date; for this lesson, today's date already
   satisfies "on or after," so it releases on the very next
   `OJSCHED.jcl` cycle - confirm that in `OPENJES.LOG` as
   `HOLD EXPIRED - AUTO-RELEASED`).
7. Try line command `CX` (cancel) on another job. Confirm a pop-up
   appears asking you to type `YES` to confirm - leave it blank and
   press PF3, and confirm the job's queue *doesn't* change (nothing
   happened, as it shouldn't for an aborted action). Now do it again
   and actually type `YES` - confirm queue `CNCL` this time, and that
   it's a genuinely different state from `HLD` - re-read `RQMTS`'s
   explanation for a cancelled job (lesson 6 covers `RQMTS` itself,
   but you can try `RQ` here early).

## Expected outcome

You can articulate the difference between HELD (with or without a
date) and CANCELLED, and which operator action clears each.

## Check your understanding

- Why does `OJSHOLDR` remove any existing `HOLDDATE=` line whenever
  the new status isn't `HELD`? What would go wrong if it didn't?
- `CLEANUP1`/`NOTIFY01` in the capstone chain (lesson 7) are
  dependency-triggered. What would `CX` (cancel) on `LOAD01` do to
  that whole downstream chain, and why?
./ ADD NAME=LP05RUN,LIST=ALL
# Lesson 5 - Rerun, Rerun From Top, Force Complete

**Objective:** The three CA-7 operator actions that override normal
scheduling - for the "something went wrong, I need to fix it right
now" situations that pure automation can't anticipate.

## Setup

Let `PAY001` -> `REPORT01` -> `ARCHIVE01` complete once (lesson 2), so
all three show `DONE`.

## Walkthrough - RERUN

1. Monitor screen, line command `RR` on `PAY001`. When prompted for a
   count, enter `3`.
2. Run `OJSCHED.jcl` repeatedly. Watch the **RUNS** column count down:
   `2`, then `1`, then `0`. Watch `OPENJES.LOG` show
   `RERUN COMPLETED ... REMAINING n` each time.
3. Confirm `REPORT01` does **not** re-fire until `RUNS` reaches `0` -
   `OJSCHED` only calls `FIRECHILDREN` on the final iteration of a
   rerun sequence.

## Walkthrough - RERUN FROM TOP

4. With the chain fully `DONE` again, line command `RT` on `PAY001`.
5. Confirm all three jobs reset to `PENDING`/`RUNNING` and cascade
   through to `DONE` again, exactly like the very first time - this
   is the difference between `RR` (rerun *this job*, N times) and
   `RT` (rerun *this job and everything downstream of it*, once).

## Walkthrough - FORCE COMPLETE

6. Pick a `PENDING` job that has a dependent (e.g. reset the chain
   again with `RT`, then immediately use `FC` on `REPORT01` before it
   would naturally fire).
7. Confirm a pop-up asks you to type `YES` to confirm - this is a
   deliberately destructive-feeling action (marking a job "done"
   without it ever having run), so it's one of the two line commands
   (along with `CX`) that ask before acting. Type `YES`.
8. Confirm `REPORT01` shows `DONE`/`RC=0000` with **no JES job ID** -
   nothing was actually submitted - and that `ARCHIVE01` still fires
   anyway, because as far as `OJSCHED` is concerned the requirement
   was satisfied.

## Expected outcome

You can explain, without looking anything up: when would you reach
for `RR` vs. `RT` vs. `FC`? (Rough real-world framing: `RR` = "run
this again, maybe several times, to work through a backlog"; `RT` =
"something upstream was wrong, redo the whole flow"; `FC` = "this
actually ran fine outside the scheduler, just let downstream work
proceed.")

## Check your understanding

- `OJSFORCE` fires dependents itself, independently of `OJSCHED`'s own
  `FIRECHILDREN`. Why does it need its own copy of that logic rather
  than calling into `OJSCHED`?
- All three of these actions are described in the README as
  "overriding" whatever state a job is in. What specific guard, that
  normally stops `OJSCHED` from re-submitting a `COMPLETE` job, do
  `OJSRERUN` and `OJSRRTOP` each have to bypass to make that happen?
- `FC` now asks for confirmation, but `RT` (rerun-from-top) doesn't -
  even though `RT` can reset an entire multi-job chain to `PENDING`,
  arguably a bigger blast radius than force-completing one job. Is
  that the right line to draw? Where would you put the boundary
  between "asks first" and "acts immediately" if you were designing
  this from scratch?
./ ADD NAME=LP06QUE,LIST=ALL
# Lesson 6 - Queue Maintenance: LQ and RQMTS

**Objective:** Use CA-7's own queue vocabulary to see the state of
your whole schedule at a glance, and drill into *why* any one job is
where it is.

## Setup

Reset the capstone chain (lesson 7 covers it fully, but you can peek
now): `EXTRACT1` -> `VALIDAT1` -> `LOAD01` -> `NOTIFY01` -> `CLEANUP1`,
all currently `PENDING` if you haven't run it yet.

## Walkthrough

1. Monitor screen, type bare `LQ`. Confirm the header shows
   `SHOWING: ALL JOBS` and every job is listed.
2. Type `LQ,REQ`. Confirm only jobs waiting on an unmet dependency
   show - `VALIDAT1`, `LOAD01`, `NOTIFY01`, `CLEANUP1` should all be
   here if `EXTRACT1` hasn't run yet (each is one unmet `WAITFOR=`
   away from ready).
3. Type `LQ,RDY`. Confirm `EXTRACT1` shows here instead (it's
   time/cycle-triggered, no dependency) - assuming it hasn't already
   fired today.
4. Demand `EXTRACT1` (`D`), let it complete, then `LQ,REQ` again.
   Confirm `VALIDAT1` moved out of `REQ` (its one dependency is now
   satisfied) while `LOAD01`/`NOTIFY01`/`CLEANUP1` are still there.
5. Type `RQMTS,JOB=CLEANUP1` (or scroll to it and use line command
   `RQ`). Read the explanation: it names `NOTIFY01` as the
   requirement and shows `NOTIFY01`'s current queue/status.
6. Type `LQ,JOB=EXTRACT1` to jump straight to one job regardless of
   queue.
7. Type bare `LQ` again to clear the filter before moving on.

## Expected outcome

You can go from "is anything stuck?" (`LQ,REQ` - anything sitting
there for a long time might indicate a broken predecessor) to "why,
specifically?" (`RQMTS`) without reading a single log file.

## Check your understanding

- `LQ,RDY` now checks real time eligibility. For a job with
  `TIME=2300`, what would `LQ,RDY` show it as at 9 AM, and why? What
  changes at 11:01 PM, and which specific piece of code (not just
  "the monitor screen") is responsible for that change?
- `RQMTS` on a job with `WAITFOR=` blank explains it's "time/cycle
  triggered." What CONTROL-table fields does `SHOWRQMTS` read to
  build that explanation, and where does it get them from (it's not
  the `OPENJES.STATE` file)?
./ ADD NAME=LP07CAP,LIST=ALL
# Lesson 7 - Capstone: A Full Multi-Stage Pipeline

**Objective:** Put everything together - cycles, dependencies, queue
maintenance, and operator overrides - against a realistic multi-stage
processing pipeline, entirely generic and not tied to any specific
product.

## The scenario

```
EXTRACT1  (05:00 daily)
   \--> VALIDAT1
          \--> LOAD01
                 \--> NOTIFY01
                        \--> CLEANUP1
```

Every job after `EXTRACT1` is purely dependency-triggered - no `TIME=`
at all. The whole pipeline plays out as one cascade once `EXTRACT1`
fires at 05:00 (or whenever you demand it for testing).

## Walkthrough

1. Confirm all five jobs are `PENDING` (use `RT` on `EXTRACT1` if
   you've run this chain before, to reset the whole thing - see
   lesson 5).
2. Demand `EXTRACT1` rather than waiting for 05:00.
3. Run `OJSCHED.jcl` repeatedly and narrate out loud (or write down)
   what each completion represents in real operational terms:
   - `EXTRACT1` complete -> "raw data has been pulled"
   - `VALIDAT1` complete -> "the extract passed validation"
   - `LOAD01` complete -> "validated data is loaded into its target"
   - `NOTIFY01` complete -> "someone was told the load finished"
   - `CLEANUP1` complete -> "work files from the run were cleaned up"
4. Use `LQ` (bare) at each stage to see the whole pipeline's state in
   one screen rather than piecing it together from the log.
5. **Now break it on purpose.** Reset the chain (`RT` on `EXTRACT1`),
   let it run through `LOAD01`, then **hold** `NOTIFY01` indefinitely
   (`H`, blank date) before it fires. Confirm `CLEANUP1` sits in `REQ`
   forever - a genuinely realistic "why hasn't the pipeline finished"
   incident, and confirm you can diagnose it with `RQMTS` without
   knowing anything in advance except "check `CLEANUP1`."
6. Resolve it: `R` (release) on `NOTIFY01`, run `OJSCHED.jcl`, confirm
   the rest of the pipeline completes.

## Expected outcome

You can look at a stuck job anywhere in a multi-stage chain, use `LQ`
and `RQMTS` to find exactly where the block is, and choose the right
operator action (`R`, `RR`, `RT`, or `FC`) to resolve it - the core
day-to-day skill this whole curriculum has been building toward.

## Check your understanding - and a real limitation to notice

This capstone's final stage uses `WAITFOR=` (each job waits for the
previous one), which is a teaching simplification: a real multi-branch
pipeline might trigger a final cleanup stage off a fixed time window
rather than off one specific upstream job finishing, especially if
"loading" isn't really one job but several running in parallel.

- Sketch (on paper - no need to actually build it) how you'd change
  `CLEANUP1`'s control-table entry to be time-triggered at, say,
  22:00 instead of `WAITFOR=NOTIFY01`.
- Now the concrete version: if the load stage actually had five
  parallel jobs instead of one, what single line would you add to
  `CLEANUP1`'s control-table entry so it waits for *all five*? (This
  is no longer hypothetical - lesson 2's `MERGE01` example is exactly
  this pattern with two predecessors instead of five. Go change
  `CLEANUP1`'s `WAITFOR=` to list several jobs, comma-separated, and
  confirm with `RQMTS,JOB=CLEANUP1` that it correctly reports every
  one of them until all are complete.)
./ ADD NAME=LP08HIST,LIST=ALL
# Lesson 8 - Run History (LRLOG)

**Objective:** Use the structured, filterable audit trail instead of
reading `OPENJES.LOG` as free text - CA-7's LRLOG concept.

## Setup

By this point in the curriculum you've triggered a wide variety of
events already: submissions, completions, a retry, a demand, a hold,
a release, a rerun. Every one of them is in `OPENJES.HISTORY` now,
not just `OPENJES.LOG`.

## Walkthrough

1. Main menu, option **5 - Run History**.
2. Bare `LH` - confirm every event you've triggered in earlier lessons
   is listed, **newest first**. Compare this to scrolling through
   `OPENJES.LOG` from lesson 1 onward - same information, but ordered
   for "what just happened" instead of "what happened first."
3. `LH,JOB=PAY001` - confirm you see only that job's events, still
   newest first, across every action you've ever taken on it (submit,
   complete, maybe a rerun or hold from earlier lessons).
4. `LH,EVENT=RETRY` - if you triggered a retry in an earlier lesson,
   confirm it shows up here even though it's mixed in with dozens of
   other unrelated events in the unfiltered view.
5. `LH,DATE=` plus today's date (`YYYYMMDD`) - confirm it matches
   everything from step 2, since you likely haven't run this across
   multiple days yet. This filter becomes useful once you have.
6. Bare `LH` again to clear the filter.

## Expected outcome

You can answer "what happened to this job, ever" or "how many retries
have occurred across the whole schedule today" by filtering a
structured screen, rather than reading through prose.

## Check your understanding

- `OJSLOG`'s calling convention changed from a single free-text blob
  to five structured fields (`jobname, event, jesid, rc, detail`).
  Pick any one call site in `OJSCHED.rexx` (e.g. the one in
  `HANDLEFAIL` for `RETRY`) and work out: which of the five fields is
  genuinely empty for that event, and why does that make sense for a
  retry specifically (as opposed to, say, a `SUBMIT` event, which
  always has a JES ID)?
- The Run History screen has no line commands - unlike the Job
  Monitor screen's `D`/`H`/`R`/`CX`/etc. Why does a pure audit trail
  not need any row-level actions, when the monitor screen's whole
  point is offering several?
- `OJSHOLDR` didn't call `OJSLOG` at all before this feature existed -
  hold/release/cancel actions were invisible to any audit trail. Find
  where that call was added, and confirm for yourself (via `LH`) that
  holding and releasing a job now actually shows up.
./ ADD NAME=LP09TRIG,LIST=ALL
# Lesson 9 - Dataset Triggers

**Objective:** Trigger a job off a dataset's arrival instead of a
time or a job completing - a real CA-7 capability this project didn't
have until now.

## Setup

`PROCESS1` in the sample control table has `WAITFORDS=
OJS.SAMPLE.FEEDFILE` and **no `TIME=` at all**. It's purely
dataset-driven.

## Walkthrough

1. Monitor screen, `LQ,JOB=PROCESS1` - confirm queue `REQ` (assuming
   `OJS.SAMPLE.FEEDFILE` doesn't already exist).
2. `RQMTS,JOB=PROCESS1` (or line command `RQ`). Confirm it reports the
   dataset by name and that it's missing.
3. Submit `jcl/MAKEFEED.jcl` - this is a utility job, not part of the
   scheduler itself; it just creates `OJS.SAMPLE.FEEDFILE`, simulating
   a feed arriving from wherever such files really come from (FTP,
   another system, a batch extract).
4. Run `OJSCHED.jcl`. Confirm `PROCESS1` fires - check `OPENJES.LOG`
   or `LH,JOB=PROCESS1` for the `SUBMIT` event. It fired with no
   `TIME=` at all, purely because the dataset now exists.
5. Confirm `OJS.SAMPLE.FEEDFILE` is gone after `PROCESS1` completes -
   its second step deletes it. This matters: without that cleanup
   step, the file would still exist tomorrow, and combined with the
   daily rollover (lesson-independent, but see the main README),
   `PROCESS1` would immediately refire on stale data instead of
   waiting for a genuinely new feed.
6. `LQ,JOB=PROCESS1` again - confirm it's back to `REQ`, correctly
   reflecting that the trigger condition is no longer met.

## Expected outcome

You can define a job that depends purely on a file's existence, watch
it sit in `REQ` indefinitely until that file shows up, and understand
why "consume the trigger" is part of the pattern, not an optional
extra step.

## Check your understanding

- `WAITFORDS=` checks *existence only* - not "has this file been
  updated since I last checked." What would go wrong if `PROCESS1`
  didn't delete `OJS.SAMPLE.FEEDFILE` in step 5, and you ran
  `OJSCHED.jcl` again the same day? What would go wrong the *next*
  day, specifically because of the daily rollover?
- A job can combine `TIME=`, `WAITFORDS=`, and `WAITFOR=` all at
  once - every condition specified must hold simultaneously. Sketch
  a control-table entry for a job that should only run at 06:00,
  only once `OJS.SAMPLE.FEEDFILE` exists, *and* only after `PAY001`
  has completed. (No need to actually build it - this is about
  reading the field reference in `OPENJES.CONTROL.txt` and combining
  three lines correctly.)
- `ALLDSNOK` (in `OJSCHED.rexx`) and the dataset-check block in
  `OJSMONX.rexx`'s classification logic are two separate pieces of
  code doing the same fundamental check. Why doesn't the project
  share one function between them, the way `ALLREQDONE` duplication
  was already accepted for multi-predecessor checking?
./ ADD NAME=LP10FLOW,LIST=ALL
# Lesson 10 - Job Flow (Structure)

**Objective:** See a whole dependency chain at once - every ancestor
and every descendant - instead of piecing it together one `RQMTS`
call at a time.

## Setup

By now your control table has several distinct chains: `PAY001` ->
`REPORT01` -> `ARCHIVE01`; `FEEDA01`+`FEEDB01` -> `MERGE01`; the
generic
capstone pipeline; and `PROCESS1` (dataset-triggered, no job
ancestors at all). Job Flow shows all of them.

## Walkthrough

1. Main menu, option **6 - Job Flow**.
2. Bare `FLOW` - confirm you see every chain as a separate indented
   tree: `PAY001` with `REPORT01` and `ARCHIVE01` nested under it;
   `FEEDA01` and `FEEDB01` each showing `MERGE01` beneath them
   (rendered **twice**, once under each parent - read on for why);
   `PROCESS1` on its own with a `(DATASET: OJS.SAMPLE.FEEDFILE)`
   annotation instead of a `(TIME=...)` one, since it has no time
   trigger at all.
3. `FLOW,JOB=MERGE01` - confirm the header shows the filtered
   description, `MERGE01` is marked `>>>`, and you see it appear
   under **both** `FEEDA01` and `FEEDB01` - this is the multi-
   predecessor case rendered from both angles rather than once.
4. Look at either occurrence of `MERGE01` in the tree - confirm it
   carries a `(REQUIRES ALL: FEEDA01,FEEDB01)` annotation so the
   relationship is unambiguous no matter which branch you're reading.
5. `FLOW,JOB=CLEANUP1` - confirm you see the *entire* five-stage
   capstone pipeline, not just `CLEANUP1` and its immediate
   predecessor, since Job Flow walks all the way back to the true
   root (`EXTRACT1`) and back down through every descendant.
6. Bare `FLOW` again to clear the filter.

## Expected outcome

You can answer "if I hold this job, what's the full blast radius -
everything upstream that leads here, and everything downstream that
depends on it" from one screen, without chaining several `RQMTS`
lookups together by hand.

## Check your understanding

- Job Flow renders a job with multiple predecessors **once under each
  parent** rather than building a graph with a single shared node.
  What would you need to add to `RENDERNODE` (in `OJSFLOWX.rexx`) to
  avoid the duplication - and what new problem would that introduce
  for a job like `MERGE01` that genuinely needs to be reachable from
  *both* `FEEDA01`'s and `FEEDB01`'s branches?
- `FINDRELEVANTROOTS` does a **backward** breadth-first search (from
  a job, following `WAITFOR=` back to predecessors) before
  `RENDERNODE` does a **forward** depth-first walk (from a root,
  following successors down). Why does the screen need both
  directions, when the run-history screen (`LH`) or the monitor
  screen (`LQ`) only ever needed one?
- `RENDERNODE` caps recursion at depth 20 as a guard against a
  control-table cycle (job A waiting on B waiting on A). Nothing else
  in this project detects or prevents such a cycle from being defined
  in the first place - what would actually happen in `OJSCHED` itself
  if someone created one? (Hint: re-read `FIRECHILDREN` and
  `ALLREQDONE` - would a real cycle cause a crash, a hang, or just
  something quietly never running?)
./ ADD NAME=LP11TYPE,LIST=ALL
# Lesson 11 - Job Types and Scheduled Scan (SSCN)

**Objective:** Understand the four ways a job enters the queue in
CA-7 terms - `AUTO`, `RUN`, `DEMAND`, and `SSCN` - and see the new
`SCAN` queue tier that previews what's coming up soon.

## Setup

By now you've triggered jobs by time, by cycle, by dependency, by
dataset, and by hand (`D`/`RR`/`RT`/`FC`). This lesson names those
patterns formally and adds one new piece: a look-ahead preview.

## Walkthrough

1. Monitor screen, `LQ`. Look at the new **TY** column. `PAY001`
   (has `TIME=`) shows `AUTO`. `MAINT01` (no `WAITFOR=`, no
   `WAITFORDS=`, only ever moved by hand) shows `RUN`.
2. Pick any sample job with a `TIME=` a few hours from now. Edit its
   `TIME=` (Job Definition screen) to 30-45 minutes from the current
   time, save, then `LQ,JOB=` it - confirm it now shows queue `SCAN`,
   not `REQ`.
3. `RQMTS` on that same job (or line command `RQ`) - confirm the
   explanation says something like "coming up soon - within the 60
   minute scan window," not the generic "remains in REQ" message.
4. `LQ,Q=SCAN` - confirm it filters to just jobs in that tier. If you
   have more than one job edited into the lookahead window, they all
   show here together - this is the "preview what's coming" screen a
   real CA-7 schedule scan gives an operator.
5. Edit the same job's `TIME=` back to something *hours* away -
   confirm it drops back to plain `REQ` (out of the lookahead
   window).
6. Demand any job (`D`), let it complete, then check `OPENJES.STATE`
   directly (via ISPF browse, or `TSO LISTDS`/edit) - confirm the 9th
   field on that job's row now reads `DEMAND`. Run the scheduler
   cycle and let some `AUTO` job fire on its own - confirm *its* 9th
   field reads `AUTO`. This field isn't shown as its own column on
   the monitor screen (see the README's honest caveats for why), but
   it's genuinely there.

## Expected outcome

You can tell, for any job, both what *kind* of trigger it has
(`AUTO` vs `RUN`) and how its *last* execution actually happened
(`AUTO` vs `DEMAND`) - plus get advance warning of what's about to
become eligible, not just what's due right now.

## Check your understanding

- `SCAN` is deliberately a *display-only* refinement - `OJSCHED`'s
  actual firing logic never changed, still the same exact `TIME=`
  match every cycle. Why does it matter that a wrong-day-of-week job
  (cycle-ineligible today) never shows `SCAN`, only `REQ`, even if
  its `TIME=` value would otherwise be "close" to now?
- `LASTTYPE` is set to `DEMAND` by `OJSDEMND`, `OJSRERUN`,
  `OJSRRTOP`, and `OJSFORCE` - four different modules, each setting
  the same literal value independently. What would happen to a job's
  `LASTTYPE` if you rerun-from-top (`RT`) a chain - does the *reset*
  step (marking descendants `PENDING`) touch `LASTTYPE` at all, and
  should it?
- The `LOOKAHEAD` constant (60 minutes) is defined separately in both
  `OJSMONX.rexx` and `OJSFLOWX.rexx`. Find both definitions. What
  would you observe on screen if you changed one but forgot the
  other?
./ ADD NAME=LP12CUST,LIST=ALL
# Lesson 12 - Build Your Own Job From Scratch

**Objective:** Define, generate JCL for, and successfully run a job
you name yourself - not `PAY001`, not any other sample, a job that
only exists because you typed it in.

## Setup

Nothing pre-built for this one. Pick your own job name - up to 8
characters, whatever you like (this walkthrough uses `MYJOB01`, but
substitute your own choice throughout).

## Walkthrough

1. Main menu, option **1 - Job Definition**. Type `ADD` on the command
   line, enter your chosen job name (e.g. `MYJOB01`) at the NEW JOB
   prompt, and press ENTER.
2. The detail panel opens. Fill in:
   - **Time**: a few minutes from now (`HHMM`, 24-hour)
   - Leave DSN/Member blank - this is exactly the case the next step
     is designed for.
3. Press ENTER to save the row, then PF3 on the list. **Confirm a
   pop-up appears**: `JCL NOT FOUND - YES=CREATE STUB, BLANK=SAVE`.
   This is `OJSJOBED` checking whether the JCL your job points at
   (defaulting to `USER.JCL(jobname)` when DSN/Member are left blank,
   the same default `OJSDEMND`/`OJSCHED` themselves use) actually
   exists yet.
4. Type `YES`. Confirm the save completes normally.
5. Browse `USER.JCL` (ISPF Option 2, or 3.4 to list members) -
   confirm a new member matching your job name exists, containing a
   minimal `IEFBR14` stub with a comment telling you to replace it.
6. Run `OJSCHED.jcl` at or after your chosen time. Check `LQ,JOB=` -
   confirm it fires, runs, and completes, exactly like any sample job
   - nothing about it being hand-built makes it second-class.
7. **Now make it actually do something.** Edit the generated stub
   (ISPF Option 2) and replace `STEP1`'s `PGM=IEFBR14` with a step
   that creates a small dataset of your choosing - anything with a
   `DD` statement and `DISP=(NEW,CATLG,DELETE)` will do. Save, run
   `OJSCHED.jcl` again (after resetting the job, e.g. `RR` for one
   more run), and confirm your own step actually executes.

## Expected outcome

You've gone from an empty control table row to a running, completing,
independently-verified custom job - using the same screen, the same
JCL location conventions, and the same scheduler engine as every
sample job in this project, with no hand-editing of `OPENJES.CONTROL`
required at any point.

## Check your understanding

- The JCL existence check runs during `REWRITECONTROL` - when you
  press PF3 on the *whole* Job Definition screen, not per-keystroke
  while you're still typing. What would go wrong (or would it?) if it
  ran instead the moment you typed a job name into a blank row, before
  you'd had a chance to fill in the rest of the fields?
- `MAKESTUB` writes a brand-new *member* into an *existing* PDS
  (`USER.JCL`) using plain `EXECIO DISKW`, not `IEBUPDTE` - the tool
  every other member-creation step in this project's install process
  uses. Both work for creating a new PDS member. Why does `IEBUPDTE`
  make sense for the install deck specifically (dozens of members,
  built once) but plain `EXECIO` makes more sense here (one member, an
  operator action taken live)?
- If you'd left the confirmation blank instead of typing `YES` in
  step 4, the job would have saved anyway, still pointing at
  `USER.JCL(MYJOB01)` - a member that still wouldn't exist. Trace
  through what would actually happen the first time `OJSCHED.jcl` ran
  and tried to submit that job. Does it fail loudly, quietly, or
  somewhere in between? (Hint: re-read `OJSSUB` and `DOSUBMIT`'s own
  failure-handling path.)
./ ADD NAME=LP13DOC,LIST=ALL
# Lesson 13 - Job Documentation

**Objective:** Attach recovery notes to a job the way real CA-7 does
(its own "DB.3" documentation database), and see why this screen
updates the control table differently than every other screen in
this project.

## Setup

`PAY001` already ships with three lines of real example documentation
- you've probably walked past it without looking. This lesson has you
actually open it, then prove it survives being edited from a
completely different screen.

## Walkthrough

1. Main menu, option **7 - Job Documentation**. Enter `PAY001`.
2. Confirm you see three existing lines about recovery steps and a
   contact extension. This came from `OPENJES.CONTROL` itself -
   `DOC=` lines, one per line of text, read by `OJSDOCX`.
3. Edit line 3, add a fourth line, PF3 to save.
4. Re-enter option 7 for `PAY001` - confirm your edit and the new
   line both persisted.
5. Now go to **option 1 - Job Definition**, scroll to `PAY001`,
   change nothing, PF3 to save anyway (a real full-table rewrite,
   like every save from this screen).
6. Check option 7 for `PAY001` again. **Confirm the documentation is
   still there.** This is the point of the lesson: `OJSJOBED`'s save
   doesn't know `DOC=` lines exist as something to display or edit -
   without a specific fix, that save would have silently deleted
   them, since a full-table rewrite can only re-emit fields it knows
   about.
7. Try a job with no documentation at all (any sample without
   `DOC=` lines) - confirm option 7 shows eight blank lines, and that
   saving with everything left blank doesn't add anything to the
   control table (no empty `DOC=` lines cluttering it).

## Expected outcome

You can attach and retrieve free-text notes per job, and you
understand *why* this project's newest screen deliberately updates
the control table differently (a surgical splice of one job's lines)
than `OJSJOBED` does (a full rebuild of the whole table) - two
different correctness strategies for two different jobs.

## Check your understanding

- `OJSJOBED` was changed to carry a job's `DOC=` lines through its
  edit session in a side-stem (`DOCN.`/`DOCL.`) it never displays.
  Walk through what would happen in step 6 above if that side-stem
  didn't exist at all - trace it through `REWRITECONTROL`'s own
  field-by-field reconstruction to see exactly where the notes would
  vanish.
- That side-stem needed a stem-wide default (`DOCN. = 0`) added after
  the fact - a brand-new job added via `ADD` in the same session
  would otherwise reference an uninitialized value. Why does a
  *pre-existing* job never hit this problem, only a brand-new one?
- `OJSDOCX` finds a job's block boundaries by scanning for the next
  `JOB=` line rather than counting a fixed number of lines. What
  would break if two jobs in `OPENJES.CONTROL` somehow ended up with
  the exact same name?
- Read `doc/CA7-FIDELITY.md`'s entry for this feature. What
  specifically does it say is faithful to real CA-7, and what does
  it say is OpenJES's own simplification? Why does that distinction
  matter if you were actually going to work at a CA-7 shop someday?
./ ADD NAME=LP14OR,LIST=ALL
# Lesson 14 - OR-Condition Triggers and Due-Out Tracking

**Objective:** Trigger a job off *any one* of several predecessors
instead of requiring all of them, and see how a deadline turns an
ordinary queue code into `LATE` - two real CA-7 concepts this project
didn't have until now.

## Setup

`ALERT01` has `WAITFORANY=MONITORA,MONITORB` - contrast this with
lesson 2's `MERGE01`, which has `WAITFOR=FEEDA01,FEEDB01` (AND logic).
`LATERPT1` has `DUEOUT=0615` alongside its normal `TIME=0600`.

## Walkthrough - OR-condition triggers

1. Monitor screen, `LQ,JOB=ALERT01` - confirm queue `REQ` (assuming
   neither `MONITORA` nor `MONITORB` has run yet today).
2. `RQMTS,JOB=ALERT01` (or `RQ`) - confirm it reports
   `JOB(ANY):MONITORA,MONITORB` and lists both with their current
   status, distinctly labeled from how `MERGE01`'s `JOB(ALL):`
   requirement would read.
3. Demand `MONITORA` only, let it complete. `LQ,JOB=ALERT01` again -
   confirm it's now `RDY` (or already fired, depending on your
   `OJSCHED.jcl` cadence) - **unlike `MERGE01`, which would still be
   `REQ`** waiting on its second AND-list member.
4. Run `OJSCHED.jcl` and confirm `ALERT01` fires having needed only
   the one completion.
5. On a fresh day (or by manually resetting both `MONITORA` and
   `MONITORB` back to `PENDING` if you want to test this same-day),
   demand `MONITORB` *instead* of `MONITORA` - confirm `ALERT01`
   fires just the same. The OR-condition doesn't care which one
   completes, only that at least one does.

## Walkthrough - due-out / late-job tracking

6. Check `LQ,JOB=LATERPT1` before 06:15 - confirm it shows `REQ` (or
   `RDY`/`SCAN` depending on the current time), same as any other
   time-triggered job.
7. Edit `LATERPT1`'s `DUEOUT=` (Job Definition screen) to a few
   minutes in the past - don't wait for real time to pass 06:15.
8. `LQ,JOB=LATERPT1` again - confirm it now shows `LATE` instead of
   whatever it showed before. `RQMTS`/`RQ` on it - confirm the
   explanation names the due-out time and says it should have
   started or finished by now.
9. Demand `LATERPT1` and let it complete. Confirm it shows `DONE`,
   *not* `LATE` - once a job reaches a terminal state, `DUEOUT=`
   stops applying. `LATE` is about ongoing risk, not a permanent mark
   against a job that eventually did finish.
10. Try `LQ,Q=LATE` - confirm it filters to just overdue jobs, the
    same generic filtering `LQ,Q=` already gave you for every other
    queue code.

## Expected outcome

You can express "any one of these is enough" instead of just "all of
these are required," and you can tell "not due yet" apart from
"overdue" at a glance - both without needing to remember which of
several similar-looking queue displays you're looking at.

## Check your understanding

- `FIRECHILDREN` (in `OJSCHED.rexx`) now checks whether a completing
  parent is named in *either* a child's `WAITFOR=` list or its
  `WAITFORANY=` list before even considering firing it. Why does
  finding the parent in one of the lists only make the child a
  *candidate* - what still has to happen before it actually fires?
- A job could combine `WAITFOR=A,B` and `WAITFORANY=C,D` at once -
  requiring both `A` and `B` complete, *and* at least one of `C` or
  `D`. Sketch a realistic scenario where you'd actually want both
  conditions on the same job, not just one or the other.
- The `LATE` overlay never applies on top of `HLD`, `CNCL`, `DONE`,
  or `FAIL`. Walk through each of those four and explain in your own
  words why "late" wouldn't add anything meaningful to any of them.
- `OJSFLOWX`'s `FINDRELEVANTROOTS` had to be updated to trace
  backward through `WAITFORANY=` links, not just `WAITFOR=`, for
  `FLOW,JOB=` filtering to work correctly on a job like `ALERT01`.
  What would you have seen instead if that fix had been skipped -
  try `FLOW,JOB=ALERT01` and reason about what the *old* code would
  have found (or failed to find).
./ ENDUP
@@
