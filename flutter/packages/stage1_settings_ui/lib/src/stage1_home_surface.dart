import 'package:flutter/material.dart';

import 'stage1_home_style.dart';

class Stage1HomeSurface extends StatelessWidget {
  const Stage1HomeSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Stage1HomeStyle.canvas(context),
        child: child,
      );
}

class Stage1ConnectionStatus extends StatelessWidget {
  const Stage1ConnectionStatus({super.key,required this.color,required this.message,this.actions=const []});
  final Color color;
  final Widget message;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context)=>Row(children:[
    Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Container(width:8,height:8,decoration:BoxDecoration(shape:BoxShape.circle,color:color))),
    message,...actions,
  ]);
}
