// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // The presentation clock supplies source animation time; no second speed multiplier.
    public sealed class UrhoPoseSampler : MonoBehaviour
    {
        private readonly Dictionary<UrhoAnimationAsset,Transform[]> bindingCache=new Dictionary<UrhoAnimationAsset,Transform[]>();
        private UrhoImportedModel model;
        private UrhoAnimationAsset animation;
        private Transform[] targets;
        private Vector3[] positions, scales;
        private Quaternion[] rotations;

        public void Bind(UrhoImportedModel source)
        {
            bindingCache.Clear();animation=null;targets=null;
            model = source;
            positions = new Vector3[source.Bones.Length]; scales = new Vector3[positions.Length]; rotations = new Quaternion[positions.Length];
            for (int i = 0; i < positions.Length; i++)
            {
                positions[i] = source.Bones[i].localPosition; scales[i] = source.Bones[i].localScale; rotations[i] = source.Bones[i].localRotation;
            }
        }
        public void SetAnimation(UrhoAnimationAsset clip)
            => SelectAnimation(clip,true);
        public void SetLayerAnimation(UrhoAnimationAsset clip)
            => SelectAnimation(clip,false);
        private void SelectAnimation(UrhoAnimationAsset clip,bool reset)
        {
            if (!model) throw new InvalidOperationException("Bind the original model before sampling.");
            animation = clip; targets = new Transform[clip.Tracks.Length];
            if(bindingCache.TryGetValue(clip,out targets)){if(reset)ResetBindPose();return;}
            targets = new Transform[clip.Tracks.Length];
            var names = new Dictionary<string, Transform>();
            foreach (var bone in model.Bones)
            {
                if (names.ContainsKey(bone.name)) throw new InvalidOperationException("Ambiguous original bone name " + bone.name);
                names.Add(bone.name, bone);
            }
            for (int i = 0; i < targets.Length; i++)
                if (!names.TryGetValue(clip.Tracks[i].BoneName, out targets[i]))
                    throw new InvalidOperationException("Original animation references missing bone " + clip.Tracks[i].BoneName);
            if(reset)ResetBindPose();
            bindingCache.Add(clip,targets);
        }
        public void ResetBindPose()
        {
            for (int i = 0; i < model.Bones.Length; i++)
            {
                model.Bones[i].localPosition = positions[i]; model.Bones[i].localRotation = rotations[i]; model.Bones[i].localScale = scales[i];
            }
        }
        private static Vector3 V(float[] keys, int at) => new Vector3(keys[at], keys[at+1], keys[at+2]);
        private static Quaternion Q(float[] keys, int at) => new Quaternion(keys[at+1], keys[at+2], keys[at+3], keys[at]);
        // Urho Quaternion::Slerp's native path. Unity's fast Slerp approximation
        // introduced measurable local-rotation error in the eight-phase source comparison.
        private static Quaternion OriginalSlerp(Quaternion a,Quaternion b,float t)
        {
            double dot=(double)a.w*b.w+(double)a.x*b.x+(double)a.y*b.y+(double)a.z*b.z;
            double sign=dot<0?-1:1;dot=Math.Abs(dot);double angle=Math.Acos(Math.Min(1,dot)),sin=Math.Sin(angle);
            double left=1-t,right=t;
            if(sin>.001){left=Math.Sin((1-t)*angle)/sin;right=Math.Sin(t*angle)/sin;}
            right*=sign;
            return new Quaternion((float)(a.x*left+b.x*right),(float)(a.y*left+b.y*right),(float)(a.z*left+b.z*right),(float)(a.w*left+b.w*right));
        }
        public void Sample(float sourceTime)=>SampleLayer(sourceTime,1,null);
        public void SampleLayer(float sourceTime,float weight,HashSet<string> excluded)
        {
            if (animation == null) throw new InvalidOperationException("No original animation is selected.");
            if (float.IsNaN(sourceTime) || float.IsInfinity(sourceTime)) throw new ArgumentOutOfRangeException(nameof(sourceTime));
            for (int i = 0; i < animation.Tracks.Length; i++)
            {
                var track = animation.Tracks[i]; int stride = track.Columns, count = track.Keys.Length / stride;
                if (count == 0 || excluded!=null&&excluded.Contains(track.BoneName)) continue;
                int low = 0, high = count - 1;
                while (low < high) { int mid = (low + high) / 2; if (track.Keys[mid*stride] < sourceTime) low = mid + 1; else high = mid; }
                int right = low * stride, left = Math.Max(0, low - 1) * stride;
                float span = track.Keys[right] - track.Keys[left];
                float alpha = span <= 0 ? 0 : Mathf.Clamp01((sourceTime - track.Keys[left]) / span);
                int offset = 1; var target = targets[i];
                if ((track.Channels & 1) != 0) { target.localPosition = Vector3.LerpUnclamped(target.localPosition,Vector3.LerpUnclamped(V(track.Keys,left+offset),V(track.Keys,right+offset),alpha),weight); offset += 3; }
                // Upstream Urho3D AnimationState applies Slerp to UANI quaternion keys.
                if ((track.Channels & 2) != 0) { target.localRotation = OriginalSlerp(target.localRotation,OriginalSlerp(Q(track.Keys,left+offset),Q(track.Keys,right+offset),alpha),weight); offset += 4; }
                if ((track.Channels & 4) != 0) target.localScale = Vector3.LerpUnclamped(target.localScale,Vector3.LerpUnclamped(V(track.Keys,left+offset),V(track.Keys,right+offset),alpha),weight);
            }
        }
    }
}
