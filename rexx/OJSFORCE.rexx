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

