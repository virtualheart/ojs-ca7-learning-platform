//OJSLIB   JOB (OJS),'OJS LIB SETUP',CLASS=A,MSGCLASS=A,
//             NOTIFY=&SYSUID
//*--------------------------------------------------------------*
//* OPENJES SCHEDULER - ONE-JOB LIBRARY RESET / SETUP             *
//*                                                              *
//* Frees the OJS/ISPF DD names, re-allocates them with the OJS   *
//* libraries first, then verifies the concatenations.           *
//* RERUNNABLE.                                                  *
//*                                                              *
//* NOTE: a batch job's allocations belong to THAT job's address  *
//* space. To fix your interactive TSO/ISPF session, run the      *
//* exec at READY instead:                                        *
//*     EX 'OJS.EXEC(OJSLIB)'                                     *
//* This JCL is the same sequence and proves OJS.EXEC, OJS.PANELS *
//* and the system ISPF libraries are all reachable.              *
//*--------------------------------------------------------------*
//RUNLIB   EXEC PGM=IKJEFT01,DYNAMNBR=30,REGION=2048K
//SYSTSPRT DD   SYSOUT=*
//SYSTSIN  DD   *
  PROFILE NOPREFIX
  FREE F(SYSEXEC)
  FREE F(ISPPLIB)
  FREE F(ISPMLIB)
  FREE F(ISPSLIB)
  FREE F(ISPTLIB)
  ALLOC FI(SYSEXEC) DA('OJS.EXEC' 'ISP.SISPEXEC', +
       'EUV.SEUVEXEC' 'SYS1.SBPXEXEC' 'CSQ520.SCSQEXEC', +
       'IOE.SIOEEXEC' 'ASU.SASUEXEC') SHR REUSE
  ALLOC FI(ISPPLIB) DA('OJS.PANELS' 'USER.ISPPLIB', +
       'ISP.SISPPENU') SHR REUSE
  ALLOC FI(ISPMLIB) DA('OJS.MSGS' 'ISP.SISPMENU') SHR REUSE
  ALLOC FI(ISPSLIB) DA('ISP.SISPSENU') SHR REUSE
  ALLOC FI(ISPTLIB) DA('ISP.SISPTENU') SHR REUSE
  LISTA ST
  LISTDS 'OJS.EXEC' MEMBERS
/*
