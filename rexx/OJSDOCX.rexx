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

